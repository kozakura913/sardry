#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

#ifndef APPLICATION_ID
#define APPLICATION_ID "com.tomadoi.app.sardry"
#endif
#ifndef APPLICATION_NAME
#define APPLICATION_NAME "Sardry"
#endif

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  // The window owned by this application. Kept so that activate requests from
  // later launches can present the existing window instead of opening another.
  GtkWindow* window;
  // Channel used by the Dart side to report that the application is quitting.
  FlMethodChannel* lifecycle_channel;
  // Set while the Dart side is shutting down; further activates are ignored so
  // that the hidden window is not shown again during the shutdown wait.
  gboolean quitting;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  // Shutdown may have started before the first frame; do not show the window
  // again in that case.
  if (self->quitting) {
    return;
  }
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Called when the window is destroyed. Clears the reference so that a later
// activate does not use a dangling pointer.
static void window_destroy_cb(GtkWidget*, MyApplication* self) {
  self->window = nullptr;
}

// Implements the lifecycle channel. The Dart side calls "setQuitting" before it
// hides the window; after that an activate from a second launch must not bring
// the window back while the process is shutting down.
static void lifecycle_method_call_cb(FlMethodChannel*,
                                     FlMethodCall* method_call,
                                     gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (g_strcmp0(fl_method_call_get_name(method_call), "setQuitting") == 0) {
    self->quitting = TRUE;
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }
  fl_method_call_respond_not_implemented(method_call, nullptr);
}

// Queues a resize on every leaf widget below |widget|.
static void queue_resize_leaves(GtkWidget* widget, gpointer) {
  if (GTK_IS_CONTAINER(widget)) {
    gtk_container_forall(GTK_CONTAINER(widget), queue_resize_leaves, nullptr);
  } else {
    gtk_widget_queue_resize(widget);
  }
}

// Workaround for https://github.com/flutter/flutter/issues/197519.
// Flutter 3.50 on Wayland uses FlViewRendererSubsurface, which only relocates
// its subsurface when it is resized or mapped. GTK 3 destroys the toplevel's
// wl_surface when the window is hidden, and when the window is shown again at
// the same size nothing reallocates the renderer, so the window stays blank.
// The renderer's own map handler runs before GDK creates the toplevel's new
// surface, so queue the resize from the toplevel's map-event, once the surface
// exists. The renderer then runs size_allocate and allocates a subsurface on
// the new parent surface.
// Remove this once the Flutter SDK contains
// https://github.com/flutter/flutter/pull/197829.
static gboolean window_map_cb(GtkWidget* window, GdkEvent* event,
                              FlView* view) {
  queue_resize_leaves(GTK_WIDGET(view), nullptr);
  return FALSE;
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  // Ignore activates while quitting: the window is already hidden and only the
  // shutdown wait remains. This also prevents a new window and lifecycle
  // channel from being created if the window was already destroyed.
  if (self->quitting) {
    return;
  }

  // A second launch only activates this instance. Show the existing window
  // again, restoring it if it was minimized or hidden (for example to the tray)
  // instead of creating another one.
  if (self->window != nullptr) {
    gtk_widget_show(GTK_WIDGET(self->window));
    gtk_window_deiconify(self->window);
    gtk_window_present(self->window);
    return;
  }

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  self->window = window;
  g_signal_connect(window, "destroy", G_CALLBACK(window_destroy_cb), self);
  gtk_window_set_default_size(window, 1280, 720);

  // If you want to use a header bar, uncomment the following lines.
  // Header bars are commonly used in GNOME based desktop environments and
  // allow additional widgets to be added to the title bar.
  // See https://docs.gtk.org/gtk3/class.HeaderBar.html
  // GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
  // gtk_widget_show(GTK_WIDGET(header_bar));
  // gtk_header_bar_set_show_close_button(header_bar, TRUE);
  // gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));

  gtk_window_set_title(window, APPLICATION_NAME);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  // Workaround for https://github.com/flutter/flutter/issues/197519, see
  // window_map_cb().
  g_signal_connect_object(window, "map-event", G_CALLBACK(window_map_cb), view,
                          (GConnectFlags)0);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_clear_object(&self->lifecycle_channel);
  FlEngine* engine = fl_view_get_engine(view);
  FlBinaryMessenger* messenger = fl_engine_get_binary_messenger(engine);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->lifecycle_channel =
      fl_method_channel_new(messenger, "com.tomadoi.app.sardry/lifecycle",
                            FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->lifecycle_channel, lifecycle_method_call_cb, self, nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_object(&self->lifecycle_channel);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  // The application ID also makes this instance unique within the session
  // when a session D-Bus is available: launching the binary again activates
  // the running instance instead of starting a second process (see
  // my_application_activate). Without D-Bus, GIO cannot enforce uniqueness.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID,
                                     nullptr));
}
