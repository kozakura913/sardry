// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'theme_editor_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ThemeEditorArgs {


/// Create a copy of ThemeEditorArgs
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ThemeEditorArgsCopyWith<ThemeEditorArgs> get copyWith => _$ThemeEditorArgsCopyWithImpl<ThemeEditorArgs>(this as ThemeEditorArgs, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ThemeEditorArgs;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ThemeEditorArgs&&(identical(other.initial, _this.initial) || other.initial == _this.initial));
}


@override
int get hashCode {
  final _this = this as ThemeEditorArgs;
  return Object.hash(runtimeType,_this.initial);
}

@override
String toString() {
  final _this = this as ThemeEditorArgs;
  return 'ThemeEditorArgs(initial: ${_this.initial})';
}


}

/// @nodoc
abstract mixin class $ThemeEditorArgsCopyWith<$Res>  {
  factory $ThemeEditorArgsCopyWith(ThemeEditorArgs value, $Res Function(ThemeEditorArgs) _then) = _$ThemeEditorArgsCopyWithImpl;
@useResult
$Res call({
 AppThemeDefinition? initial
});


$AppThemeDefinitionCopyWith<$Res>? get initial;

}
/// @nodoc
class _$ThemeEditorArgsCopyWithImpl<$Res>
    implements $ThemeEditorArgsCopyWith<$Res> {
  _$ThemeEditorArgsCopyWithImpl(this._self, this._then);

  final ThemeEditorArgs _self;
  final $Res Function(ThemeEditorArgs) _then;

/// Create a copy of ThemeEditorArgs
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? initial = freezed,}) {
  return _then(ThemeEditorArgs(
initial: freezed == initial ? _self.initial : initial // ignore: cast_nullable_to_non_nullable
as AppThemeDefinition?,
  ));
}
/// Create a copy of ThemeEditorArgs
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AppThemeDefinitionCopyWith<$Res>? get initial {
    if (_self.initial == null) {
    return null;
  }

  return $AppThemeDefinitionCopyWith<$Res>(_self.initial!, (value) {
    return _then(_self.copyWith(initial: value));
  });
}
}


/// Adds pattern-matching-related methods to [ThemeEditorArgs].
extension ThemeEditorArgsPatterns on ThemeEditorArgs {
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

/// @nodoc
mixin _$ThemeEditorState {


/// Create a copy of ThemeEditorState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ThemeEditorStateCopyWith<ThemeEditorState> get copyWith => _$ThemeEditorStateCopyWithImpl<ThemeEditorState>(this as ThemeEditorState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ThemeEditorState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ThemeEditorState&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.dark, _this.dark) || other.dark == _this.dark)&&(identical(other.light, _this.light) || other.light == _this.light)&&(identical(other.editing, _this.editing) || other.editing == _this.editing)&&(identical(other.showDetails, _this.showDetails) || other.showDetails == _this.showDetails)&&(identical(other.nameError, _this.nameError) || other.nameError == _this.nameError));
}


@override
int get hashCode {
  final _this = this as ThemeEditorState;
  return Object.hash(runtimeType,_this.id,_this.name,_this.dark,_this.light,_this.editing,_this.showDetails,_this.nameError);
}

@override
String toString() {
  final _this = this as ThemeEditorState;
  return 'ThemeEditorState(id: ${_this.id}, name: ${_this.name}, dark: ${_this.dark}, light: ${_this.light}, editing: ${_this.editing}, showDetails: ${_this.showDetails}, nameError: ${_this.nameError})';
}


}

/// @nodoc
abstract mixin class $ThemeEditorStateCopyWith<$Res>  {
  factory $ThemeEditorStateCopyWith(ThemeEditorState value, $Res Function(ThemeEditorState) _then) = _$ThemeEditorStateCopyWithImpl;
@useResult
$Res call({
 String id, String name, AppPalette dark, AppPalette light, Brightness editing, bool showDetails, bool nameError
});


$AppPaletteCopyWith<$Res> get dark;$AppPaletteCopyWith<$Res> get light;

}
/// @nodoc
class _$ThemeEditorStateCopyWithImpl<$Res>
    implements $ThemeEditorStateCopyWith<$Res> {
  _$ThemeEditorStateCopyWithImpl(this._self, this._then);

  final ThemeEditorState _self;
  final $Res Function(ThemeEditorState) _then;

/// Create a copy of ThemeEditorState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? dark = null,Object? light = null,Object? editing = null,Object? showDetails = null,Object? nameError = null,}) {
  return _then(ThemeEditorState(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,dark: null == dark ? _self.dark : dark // ignore: cast_nullable_to_non_nullable
as AppPalette,light: null == light ? _self.light : light // ignore: cast_nullable_to_non_nullable
as AppPalette,editing: null == editing ? _self.editing : editing // ignore: cast_nullable_to_non_nullable
as Brightness,showDetails: null == showDetails ? _self.showDetails : showDetails // ignore: cast_nullable_to_non_nullable
as bool,nameError: null == nameError ? _self.nameError : nameError // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}
/// Create a copy of ThemeEditorState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AppPaletteCopyWith<$Res> get dark {
  
  return $AppPaletteCopyWith<$Res>(_self.dark, (value) {
    return _then(_self.copyWith(dark: value));
  });
}/// Create a copy of ThemeEditorState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AppPaletteCopyWith<$Res> get light {
  
  return $AppPaletteCopyWith<$Res>(_self.light, (value) {
    return _then(_self.copyWith(light: value));
  });
}
}


/// Adds pattern-matching-related methods to [ThemeEditorState].
extension ThemeEditorStatePatterns on ThemeEditorState {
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
