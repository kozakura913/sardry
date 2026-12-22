// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'general_settings.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$GeneralSettings {


/// Create a copy of GeneralSettings
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$GeneralSettingsCopyWith<GeneralSettings> get copyWith => _$GeneralSettingsCopyWithImpl<GeneralSettings>(this as GeneralSettings, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as GeneralSettings;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is GeneralSettings&&(identical(other.imageAutoLoadMode, _this.imageAutoLoadMode) || other.imageAutoLoadMode == _this.imageAutoLoadMode)&&(identical(other.autoWatchVideoStreams, _this.autoWatchVideoStreams) || other.autoWatchVideoStreams == _this.autoWatchVideoStreams)&&(identical(other.autoResizeUploadImages, _this.autoResizeUploadImages) || other.autoResizeUploadImages == _this.autoResizeUploadImages)&&(identical(other.convertUploadImagesToWebp, _this.convertUploadImagesToWebp) || other.convertUploadImagesToWebp == _this.convertUploadImagesToWebp));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as GeneralSettings;
  return Object.hash(runtimeType,_this.imageAutoLoadMode,_this.autoWatchVideoStreams,_this.autoResizeUploadImages,_this.convertUploadImagesToWebp);
}

@override
String toString() {
  final _this = this as GeneralSettings;
  return 'GeneralSettings(imageAutoLoadMode: ${_this.imageAutoLoadMode}, autoWatchVideoStreams: ${_this.autoWatchVideoStreams}, autoResizeUploadImages: ${_this.autoResizeUploadImages}, convertUploadImagesToWebp: ${_this.convertUploadImagesToWebp})';
}


}

/// @nodoc
abstract mixin class $GeneralSettingsCopyWith<$Res>  {
  factory $GeneralSettingsCopyWith(GeneralSettings value, $Res Function(GeneralSettings) _then) = _$GeneralSettingsCopyWithImpl;
@useResult
$Res call({
 ImageAutoLoadMode imageAutoLoadMode, bool autoWatchVideoStreams, bool autoResizeUploadImages, bool convertUploadImagesToWebp
});




}
/// @nodoc
class _$GeneralSettingsCopyWithImpl<$Res>
    implements $GeneralSettingsCopyWith<$Res> {
  _$GeneralSettingsCopyWithImpl(this._self, this._then);

  final GeneralSettings _self;
  final $Res Function(GeneralSettings) _then;

/// Create a copy of GeneralSettings
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? imageAutoLoadMode = null,Object? autoWatchVideoStreams = null,Object? autoResizeUploadImages = null,Object? convertUploadImagesToWebp = null,}) {
  return _then(GeneralSettings(
imageAutoLoadMode: null == imageAutoLoadMode ? _self.imageAutoLoadMode : imageAutoLoadMode // ignore: cast_nullable_to_non_nullable
as ImageAutoLoadMode,autoWatchVideoStreams: null == autoWatchVideoStreams ? _self.autoWatchVideoStreams : autoWatchVideoStreams // ignore: cast_nullable_to_non_nullable
as bool,autoResizeUploadImages: null == autoResizeUploadImages ? _self.autoResizeUploadImages : autoResizeUploadImages // ignore: cast_nullable_to_non_nullable
as bool,convertUploadImagesToWebp: null == convertUploadImagesToWebp ? _self.convertUploadImagesToWebp : convertUploadImagesToWebp // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [GeneralSettings].
extension GeneralSettingsPatterns on GeneralSettings {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({required TResult orElse(),}){
final _that = this;
switch (_that) {
case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(){
final _that = this;
switch (_that) {
case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(){
final _that = this;
switch (_that) {
case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({required TResult orElse(),}) {final _that = this;
switch (_that) {
case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>() {final _that = this;
switch (_that) {
case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>() {final _that = this;
switch (_that) {
case _:
  return null;

}
}

}

// dart format on
