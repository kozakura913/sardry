// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'app_typography.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$AppTypography {


/// Create a copy of AppTypography
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AppTypographyCopyWith<AppTypography> get copyWith => _$AppTypographyCopyWithImpl<AppTypography>(this as AppTypography, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as AppTypography;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AppTypography&&(identical(other.header, _this.header) || other.header == _this.header)&&(identical(other.category, _this.category) || other.category == _this.category)&&(identical(other.room, _this.room) || other.room == _this.room)&&(identical(other.user, _this.user) || other.user == _this.user)&&(identical(other.message, _this.message) || other.message == _this.message)&&(identical(other.time, _this.time) || other.time == _this.time)&&(identical(other.dim, _this.dim) || other.dim == _this.dim)&&(identical(other.section, _this.section) || other.section == _this.section)&&(identical(other.handle, _this.handle) || other.handle == _this.handle)&&(identical(other.code, _this.code) || other.code == _this.code));
}


@override
int get hashCode {
  final _this = this as AppTypography;
  return Object.hash(runtimeType,_this.header,_this.category,_this.room,_this.user,_this.message,_this.time,_this.dim,_this.section,_this.handle,_this.code);
}

@override
String toString() {
  final _this = this as AppTypography;
  return 'AppTypography(header: ${_this.header}, category: ${_this.category}, room: ${_this.room}, user: ${_this.user}, message: ${_this.message}, time: ${_this.time}, dim: ${_this.dim}, section: ${_this.section}, handle: ${_this.handle}, code: ${_this.code})';
}


}

/// @nodoc
abstract mixin class $AppTypographyCopyWith<$Res>  {
  factory $AppTypographyCopyWith(AppTypography value, $Res Function(AppTypography) _then) = _$AppTypographyCopyWithImpl;
@useResult
$Res call({
 TextStyle header, TextStyle category, TextStyle room, TextStyle user, TextStyle message, TextStyle time, TextStyle dim, TextStyle section, TextStyle handle, TextStyle code
});




}
/// @nodoc
class _$AppTypographyCopyWithImpl<$Res>
    implements $AppTypographyCopyWith<$Res> {
  _$AppTypographyCopyWithImpl(this._self, this._then);

  final AppTypography _self;
  final $Res Function(AppTypography) _then;

/// Create a copy of AppTypography
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? header = null,Object? category = null,Object? room = null,Object? user = null,Object? message = null,Object? time = null,Object? dim = null,Object? section = null,Object? handle = null,Object? code = null,}) {
  return _then(AppTypography(
header: null == header ? _self.header : header // ignore: cast_nullable_to_non_nullable
as TextStyle,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as TextStyle,room: null == room ? _self.room : room // ignore: cast_nullable_to_non_nullable
as TextStyle,user: null == user ? _self.user : user // ignore: cast_nullable_to_non_nullable
as TextStyle,message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as TextStyle,time: null == time ? _self.time : time // ignore: cast_nullable_to_non_nullable
as TextStyle,dim: null == dim ? _self.dim : dim // ignore: cast_nullable_to_non_nullable
as TextStyle,section: null == section ? _self.section : section // ignore: cast_nullable_to_non_nullable
as TextStyle,handle: null == handle ? _self.handle : handle // ignore: cast_nullable_to_non_nullable
as TextStyle,code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as TextStyle,
  ));
}

}


/// Adds pattern-matching-related methods to [AppTypography].
extension AppTypographyPatterns on AppTypography {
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
