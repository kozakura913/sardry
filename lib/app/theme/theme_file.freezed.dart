// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'theme_file.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ThemeImportResult implements DiagnosticableTreeMixin {




@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
    ..add(DiagnosticsProperty('type', 'ThemeImportResult'))
    ;
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ThemeImportResult);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
    return 'ThemeImportResult()';
}


}

/// @nodoc
class $ThemeImportResultCopyWith<$Res>  {
$ThemeImportResultCopyWith(ThemeImportResult _, $Res Function(ThemeImportResult) __);
}


/// Adds pattern-matching-related methods to [ThemeImportResult].
extension ThemeImportResultPatterns on ThemeImportResult {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( ThemeImportSuccess value)?  success,TResult Function( ThemeImportCancelled value)?  cancelled,TResult Function( ThemeImportFailure value)?  failure,required TResult orElse(),}){
final _that = this;
switch (_that) {
case ThemeImportSuccess() when success != null:
return success(_that);case ThemeImportCancelled() when cancelled != null:
return cancelled(_that);case ThemeImportFailure() when failure != null:
return failure(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( ThemeImportSuccess value)  success,required TResult Function( ThemeImportCancelled value)  cancelled,required TResult Function( ThemeImportFailure value)  failure,}){
final _that = this;
switch (_that) {
case ThemeImportSuccess():
return success(_that);case ThemeImportCancelled():
return cancelled(_that);case ThemeImportFailure():
return failure(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( ThemeImportSuccess value)?  success,TResult? Function( ThemeImportCancelled value)?  cancelled,TResult? Function( ThemeImportFailure value)?  failure,}){
final _that = this;
switch (_that) {
case ThemeImportSuccess() when success != null:
return success(_that);case ThemeImportCancelled() when cancelled != null:
return cancelled(_that);case ThemeImportFailure() when failure != null:
return failure(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( AppThemeDefinition definition)?  success,TResult Function()?  cancelled,TResult Function( ThemeFileErrorKind errorKind,  String? message)?  failure,required TResult orElse(),}) {final _that = this;
switch (_that) {
case ThemeImportSuccess() when success != null:
return success(_that.definition);case ThemeImportCancelled() when cancelled != null:
return cancelled();case ThemeImportFailure() when failure != null:
return failure(_that.errorKind,_that.message);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( AppThemeDefinition definition)  success,required TResult Function()  cancelled,required TResult Function( ThemeFileErrorKind errorKind,  String? message)  failure,}) {final _that = this;
switch (_that) {
case ThemeImportSuccess():
return success(_that.definition);case ThemeImportCancelled():
return cancelled();case ThemeImportFailure():
return failure(_that.errorKind,_that.message);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( AppThemeDefinition definition)?  success,TResult? Function()?  cancelled,TResult? Function( ThemeFileErrorKind errorKind,  String? message)?  failure,}) {final _that = this;
switch (_that) {
case ThemeImportSuccess() when success != null:
return success(_that.definition);case ThemeImportCancelled() when cancelled != null:
return cancelled();case ThemeImportFailure() when failure != null:
return failure(_that.errorKind,_that.message);case _:
  return null;

}
}

}

/// @nodoc


class ThemeImportSuccess with DiagnosticableTreeMixin implements ThemeImportResult {
  const ThemeImportSuccess(this.definition);
  

 final  AppThemeDefinition definition;

/// Create a copy of ThemeImportResult
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ThemeImportSuccessCopyWith<ThemeImportSuccess> get copyWith => _$ThemeImportSuccessCopyWithImpl<ThemeImportSuccess>(this, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
    ..add(DiagnosticsProperty('type', 'ThemeImportResult.success'))
    ..add(DiagnosticsProperty('definition', definition));
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ThemeImportSuccess&&(identical(other.definition, definition) || other.definition == definition));
}


@override
int get hashCode {
    return Object.hash(runtimeType,definition);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
    return 'ThemeImportResult.success(definition: $definition)';
}


}

/// @nodoc
abstract mixin class $ThemeImportSuccessCopyWith<$Res> implements $ThemeImportResultCopyWith<$Res> {
  factory $ThemeImportSuccessCopyWith(ThemeImportSuccess value, $Res Function(ThemeImportSuccess) _then) = _$ThemeImportSuccessCopyWithImpl;
@useResult
$Res call({
 AppThemeDefinition definition
});


$AppThemeDefinitionCopyWith<$Res> get definition;

}
/// @nodoc
class _$ThemeImportSuccessCopyWithImpl<$Res>
    implements $ThemeImportSuccessCopyWith<$Res> {
  _$ThemeImportSuccessCopyWithImpl(this._self, this._then);

  final ThemeImportSuccess _self;
  final $Res Function(ThemeImportSuccess) _then;

/// Create a copy of ThemeImportResult
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? definition = null,}) {
  return _then(ThemeImportSuccess(
null == definition ? _self.definition : definition // ignore: cast_nullable_to_non_nullable
as AppThemeDefinition,
  ));
}

/// Create a copy of ThemeImportResult
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AppThemeDefinitionCopyWith<$Res> get definition {
  
  return $AppThemeDefinitionCopyWith<$Res>(_self.definition, (value) {
    return _then(_self.copyWith(definition: value));
  });
}
}

/// @nodoc


class ThemeImportCancelled with DiagnosticableTreeMixin implements ThemeImportResult {
  const ThemeImportCancelled();
  





@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
    ..add(DiagnosticsProperty('type', 'ThemeImportResult.cancelled'))
    ;
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ThemeImportCancelled);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
    return 'ThemeImportResult.cancelled()';
}


}




/// @nodoc


class ThemeImportFailure with DiagnosticableTreeMixin implements ThemeImportResult {
  const ThemeImportFailure(this.errorKind, [this.message]);
  

 final  ThemeFileErrorKind errorKind;
 final  String? message;

/// Create a copy of ThemeImportResult
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ThemeImportFailureCopyWith<ThemeImportFailure> get copyWith => _$ThemeImportFailureCopyWithImpl<ThemeImportFailure>(this, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
    ..add(DiagnosticsProperty('type', 'ThemeImportResult.failure'))
    ..add(DiagnosticsProperty('errorKind', errorKind))..add(DiagnosticsProperty('message', message));
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ThemeImportFailure&&(identical(other.errorKind, errorKind) || other.errorKind == errorKind)&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode {
    return Object.hash(runtimeType,errorKind,message);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
    return 'ThemeImportResult.failure(errorKind: $errorKind, message: $message)';
}


}

/// @nodoc
abstract mixin class $ThemeImportFailureCopyWith<$Res> implements $ThemeImportResultCopyWith<$Res> {
  factory $ThemeImportFailureCopyWith(ThemeImportFailure value, $Res Function(ThemeImportFailure) _then) = _$ThemeImportFailureCopyWithImpl;
@useResult
$Res call({
 ThemeFileErrorKind errorKind, String? message
});




}
/// @nodoc
class _$ThemeImportFailureCopyWithImpl<$Res>
    implements $ThemeImportFailureCopyWith<$Res> {
  _$ThemeImportFailureCopyWithImpl(this._self, this._then);

  final ThemeImportFailure _self;
  final $Res Function(ThemeImportFailure) _then;

/// Create a copy of ThemeImportResult
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? errorKind = null,Object? message = freezed,}) {
  return _then(ThemeImportFailure(
null == errorKind ? _self.errorKind : errorKind // ignore: cast_nullable_to_non_nullable
as ThemeFileErrorKind,freezed == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc
mixin _$ThemeExportResult implements DiagnosticableTreeMixin {




@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
    ..add(DiagnosticsProperty('type', 'ThemeExportResult'))
    ;
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ThemeExportResult);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
    return 'ThemeExportResult()';
}


}

/// @nodoc
class $ThemeExportResultCopyWith<$Res>  {
$ThemeExportResultCopyWith(ThemeExportResult _, $Res Function(ThemeExportResult) __);
}


/// Adds pattern-matching-related methods to [ThemeExportResult].
extension ThemeExportResultPatterns on ThemeExportResult {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( ThemeExportSuccess value)?  success,TResult Function( ThemeExportCancelled value)?  cancelled,TResult Function( ThemeExportFailure value)?  failure,required TResult orElse(),}){
final _that = this;
switch (_that) {
case ThemeExportSuccess() when success != null:
return success(_that);case ThemeExportCancelled() when cancelled != null:
return cancelled(_that);case ThemeExportFailure() when failure != null:
return failure(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( ThemeExportSuccess value)  success,required TResult Function( ThemeExportCancelled value)  cancelled,required TResult Function( ThemeExportFailure value)  failure,}){
final _that = this;
switch (_that) {
case ThemeExportSuccess():
return success(_that);case ThemeExportCancelled():
return cancelled(_that);case ThemeExportFailure():
return failure(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( ThemeExportSuccess value)?  success,TResult? Function( ThemeExportCancelled value)?  cancelled,TResult? Function( ThemeExportFailure value)?  failure,}){
final _that = this;
switch (_that) {
case ThemeExportSuccess() when success != null:
return success(_that);case ThemeExportCancelled() when cancelled != null:
return cancelled(_that);case ThemeExportFailure() when failure != null:
return failure(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  success,TResult Function()?  cancelled,TResult Function( ThemeFileErrorKind errorKind,  String? message)?  failure,required TResult orElse(),}) {final _that = this;
switch (_that) {
case ThemeExportSuccess() when success != null:
return success();case ThemeExportCancelled() when cancelled != null:
return cancelled();case ThemeExportFailure() when failure != null:
return failure(_that.errorKind,_that.message);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  success,required TResult Function()  cancelled,required TResult Function( ThemeFileErrorKind errorKind,  String? message)  failure,}) {final _that = this;
switch (_that) {
case ThemeExportSuccess():
return success();case ThemeExportCancelled():
return cancelled();case ThemeExportFailure():
return failure(_that.errorKind,_that.message);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  success,TResult? Function()?  cancelled,TResult? Function( ThemeFileErrorKind errorKind,  String? message)?  failure,}) {final _that = this;
switch (_that) {
case ThemeExportSuccess() when success != null:
return success();case ThemeExportCancelled() when cancelled != null:
return cancelled();case ThemeExportFailure() when failure != null:
return failure(_that.errorKind,_that.message);case _:
  return null;

}
}

}

/// @nodoc


class ThemeExportSuccess with DiagnosticableTreeMixin implements ThemeExportResult {
  const ThemeExportSuccess();
  





@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
    ..add(DiagnosticsProperty('type', 'ThemeExportResult.success'))
    ;
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ThemeExportSuccess);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
    return 'ThemeExportResult.success()';
}


}




/// @nodoc


class ThemeExportCancelled with DiagnosticableTreeMixin implements ThemeExportResult {
  const ThemeExportCancelled();
  





@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
    ..add(DiagnosticsProperty('type', 'ThemeExportResult.cancelled'))
    ;
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ThemeExportCancelled);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
    return 'ThemeExportResult.cancelled()';
}


}




/// @nodoc


class ThemeExportFailure with DiagnosticableTreeMixin implements ThemeExportResult {
  const ThemeExportFailure(this.errorKind, [this.message]);
  

 final  ThemeFileErrorKind errorKind;
 final  String? message;

/// Create a copy of ThemeExportResult
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ThemeExportFailureCopyWith<ThemeExportFailure> get copyWith => _$ThemeExportFailureCopyWithImpl<ThemeExportFailure>(this, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
    ..add(DiagnosticsProperty('type', 'ThemeExportResult.failure'))
    ..add(DiagnosticsProperty('errorKind', errorKind))..add(DiagnosticsProperty('message', message));
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ThemeExportFailure&&(identical(other.errorKind, errorKind) || other.errorKind == errorKind)&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode {
    return Object.hash(runtimeType,errorKind,message);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
    return 'ThemeExportResult.failure(errorKind: $errorKind, message: $message)';
}


}

/// @nodoc
abstract mixin class $ThemeExportFailureCopyWith<$Res> implements $ThemeExportResultCopyWith<$Res> {
  factory $ThemeExportFailureCopyWith(ThemeExportFailure value, $Res Function(ThemeExportFailure) _then) = _$ThemeExportFailureCopyWithImpl;
@useResult
$Res call({
 ThemeFileErrorKind errorKind, String? message
});




}
/// @nodoc
class _$ThemeExportFailureCopyWithImpl<$Res>
    implements $ThemeExportFailureCopyWith<$Res> {
  _$ThemeExportFailureCopyWithImpl(this._self, this._then);

  final ThemeExportFailure _self;
  final $Res Function(ThemeExportFailure) _then;

/// Create a copy of ThemeExportResult
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? errorKind = null,Object? message = freezed,}) {
  return _then(ThemeExportFailure(
null == errorKind ? _self.errorKind : errorKind // ignore: cast_nullable_to_non_nullable
as ThemeFileErrorKind,freezed == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
