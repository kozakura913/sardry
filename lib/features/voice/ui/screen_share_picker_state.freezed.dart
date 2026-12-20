// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'screen_share_picker_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ScreenShareSourcesState {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ScreenShareSourcesState);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'ScreenShareSourcesState()';
}


}

/// @nodoc
class $ScreenShareSourcesStateCopyWith<$Res>  {
$ScreenShareSourcesStateCopyWith(ScreenShareSourcesState _, $Res Function(ScreenShareSourcesState) __);
}


/// Adds pattern-matching-related methods to [ScreenShareSourcesState].
extension ScreenShareSourcesStatePatterns on ScreenShareSourcesState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( ScreenShareSourcesLoading value)?  loading,TResult Function( ScreenShareSourcesReady value)?  ready,TResult Function( ScreenShareSourcesFailed value)?  failed,required TResult orElse(),}){
final _that = this;
switch (_that) {
case ScreenShareSourcesLoading() when loading != null:
return loading(_that);case ScreenShareSourcesReady() when ready != null:
return ready(_that);case ScreenShareSourcesFailed() when failed != null:
return failed(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( ScreenShareSourcesLoading value)  loading,required TResult Function( ScreenShareSourcesReady value)  ready,required TResult Function( ScreenShareSourcesFailed value)  failed,}){
final _that = this;
switch (_that) {
case ScreenShareSourcesLoading():
return loading(_that);case ScreenShareSourcesReady():
return ready(_that);case ScreenShareSourcesFailed():
return failed(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( ScreenShareSourcesLoading value)?  loading,TResult? Function( ScreenShareSourcesReady value)?  ready,TResult? Function( ScreenShareSourcesFailed value)?  failed,}){
final _that = this;
switch (_that) {
case ScreenShareSourcesLoading() when loading != null:
return loading(_that);case ScreenShareSourcesReady() when ready != null:
return ready(_that);case ScreenShareSourcesFailed() when failed != null:
return failed(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  loading,TResult Function( List<VoiceScreenShareSource> sources)?  ready,TResult Function( Object error)?  failed,required TResult orElse(),}) {final _that = this;
switch (_that) {
case ScreenShareSourcesLoading() when loading != null:
return loading();case ScreenShareSourcesReady() when ready != null:
return ready(_that.sources);case ScreenShareSourcesFailed() when failed != null:
return failed(_that.error);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  loading,required TResult Function( List<VoiceScreenShareSource> sources)  ready,required TResult Function( Object error)  failed,}) {final _that = this;
switch (_that) {
case ScreenShareSourcesLoading():
return loading();case ScreenShareSourcesReady():
return ready(_that.sources);case ScreenShareSourcesFailed():
return failed(_that.error);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  loading,TResult? Function( List<VoiceScreenShareSource> sources)?  ready,TResult? Function( Object error)?  failed,}) {final _that = this;
switch (_that) {
case ScreenShareSourcesLoading() when loading != null:
return loading();case ScreenShareSourcesReady() when ready != null:
return ready(_that.sources);case ScreenShareSourcesFailed() when failed != null:
return failed(_that.error);case _:
  return null;

}
}

}

/// @nodoc


class ScreenShareSourcesLoading implements ScreenShareSourcesState {
  const ScreenShareSourcesLoading();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ScreenShareSourcesLoading);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'ScreenShareSourcesState.loading()';
}


}




/// @nodoc


class ScreenShareSourcesReady implements ScreenShareSourcesState {
  const ScreenShareSourcesReady( List<VoiceScreenShareSource> sources): _sources = sources;
  

 final  List<VoiceScreenShareSource> _sources;
 List<VoiceScreenShareSource> get sources {
  if (_sources is EqualUnmodifiableListView) return _sources;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_sources);
}


/// Create a copy of ScreenShareSourcesState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ScreenShareSourcesReadyCopyWith<ScreenShareSourcesReady> get copyWith => _$ScreenShareSourcesReadyCopyWithImpl<ScreenShareSourcesReady>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ScreenShareSourcesReady&&const DeepCollectionEquality().equals(other.sources, _sources));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_sources));
}

@override
String toString() {
    return 'ScreenShareSourcesState.ready(sources: $sources)';
}


}

/// @nodoc
abstract mixin class $ScreenShareSourcesReadyCopyWith<$Res> implements $ScreenShareSourcesStateCopyWith<$Res> {
  factory $ScreenShareSourcesReadyCopyWith(ScreenShareSourcesReady value, $Res Function(ScreenShareSourcesReady) _then) = _$ScreenShareSourcesReadyCopyWithImpl;
@useResult
$Res call({
 List<VoiceScreenShareSource> sources
});




}
/// @nodoc
class _$ScreenShareSourcesReadyCopyWithImpl<$Res>
    implements $ScreenShareSourcesReadyCopyWith<$Res> {
  _$ScreenShareSourcesReadyCopyWithImpl(this._self, this._then);

  final ScreenShareSourcesReady _self;
  final $Res Function(ScreenShareSourcesReady) _then;

/// Create a copy of ScreenShareSourcesState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? sources = null,}) {
  return _then(ScreenShareSourcesReady(
null == sources ? _self._sources : sources // ignore: cast_nullable_to_non_nullable
as List<VoiceScreenShareSource>,
  ));
}


}

/// @nodoc


class ScreenShareSourcesFailed implements ScreenShareSourcesState {
  const ScreenShareSourcesFailed(this.error);
  

 final  Object error;

/// Create a copy of ScreenShareSourcesState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ScreenShareSourcesFailedCopyWith<ScreenShareSourcesFailed> get copyWith => _$ScreenShareSourcesFailedCopyWithImpl<ScreenShareSourcesFailed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ScreenShareSourcesFailed&&const DeepCollectionEquality().equals(other.error, error));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(error));
}

@override
String toString() {
    return 'ScreenShareSourcesState.failed(error: $error)';
}


}

/// @nodoc
abstract mixin class $ScreenShareSourcesFailedCopyWith<$Res> implements $ScreenShareSourcesStateCopyWith<$Res> {
  factory $ScreenShareSourcesFailedCopyWith(ScreenShareSourcesFailed value, $Res Function(ScreenShareSourcesFailed) _then) = _$ScreenShareSourcesFailedCopyWithImpl;
@useResult
$Res call({
 Object error
});




}
/// @nodoc
class _$ScreenShareSourcesFailedCopyWithImpl<$Res>
    implements $ScreenShareSourcesFailedCopyWith<$Res> {
  _$ScreenShareSourcesFailedCopyWithImpl(this._self, this._then);

  final ScreenShareSourcesFailed _self;
  final $Res Function(ScreenShareSourcesFailed) _then;

/// Create a copy of ScreenShareSourcesState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? error = null,}) {
  return _then(ScreenShareSourcesFailed(
null == error ? _self.error : error ,
  ));
}


}

/// @nodoc
mixin _$NativeScreenShareState {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is NativeScreenShareState);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'NativeScreenShareState()';
}


}

/// @nodoc
class $NativeScreenShareStateCopyWith<$Res>  {
$NativeScreenShareStateCopyWith(NativeScreenShareState _, $Res Function(NativeScreenShareState) __);
}


/// Adds pattern-matching-related methods to [NativeScreenShareState].
extension NativeScreenShareStatePatterns on NativeScreenShareState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( NativeScreenShareIdle value)?  idle,TResult Function( NativeScreenSharePreparing value)?  preparing,TResult Function( NativeScreenShareReady value)?  ready,TResult Function( NativeScreenShareFailed value)?  failed,required TResult orElse(),}){
final _that = this;
switch (_that) {
case NativeScreenShareIdle() when idle != null:
return idle(_that);case NativeScreenSharePreparing() when preparing != null:
return preparing(_that);case NativeScreenShareReady() when ready != null:
return ready(_that);case NativeScreenShareFailed() when failed != null:
return failed(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( NativeScreenShareIdle value)  idle,required TResult Function( NativeScreenSharePreparing value)  preparing,required TResult Function( NativeScreenShareReady value)  ready,required TResult Function( NativeScreenShareFailed value)  failed,}){
final _that = this;
switch (_that) {
case NativeScreenShareIdle():
return idle(_that);case NativeScreenSharePreparing():
return preparing(_that);case NativeScreenShareReady():
return ready(_that);case NativeScreenShareFailed():
return failed(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( NativeScreenShareIdle value)?  idle,TResult? Function( NativeScreenSharePreparing value)?  preparing,TResult? Function( NativeScreenShareReady value)?  ready,TResult? Function( NativeScreenShareFailed value)?  failed,}){
final _that = this;
switch (_that) {
case NativeScreenShareIdle() when idle != null:
return idle(_that);case NativeScreenSharePreparing() when preparing != null:
return preparing(_that);case NativeScreenShareReady() when ready != null:
return ready(_that);case NativeScreenShareFailed() when failed != null:
return failed(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  idle,TResult Function()?  preparing,TResult Function( PreparedScreenShare prepared)?  ready,TResult Function( Object error)?  failed,required TResult orElse(),}) {final _that = this;
switch (_that) {
case NativeScreenShareIdle() when idle != null:
return idle();case NativeScreenSharePreparing() when preparing != null:
return preparing();case NativeScreenShareReady() when ready != null:
return ready(_that.prepared);case NativeScreenShareFailed() when failed != null:
return failed(_that.error);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  idle,required TResult Function()  preparing,required TResult Function( PreparedScreenShare prepared)  ready,required TResult Function( Object error)  failed,}) {final _that = this;
switch (_that) {
case NativeScreenShareIdle():
return idle();case NativeScreenSharePreparing():
return preparing();case NativeScreenShareReady():
return ready(_that.prepared);case NativeScreenShareFailed():
return failed(_that.error);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  idle,TResult? Function()?  preparing,TResult? Function( PreparedScreenShare prepared)?  ready,TResult? Function( Object error)?  failed,}) {final _that = this;
switch (_that) {
case NativeScreenShareIdle() when idle != null:
return idle();case NativeScreenSharePreparing() when preparing != null:
return preparing();case NativeScreenShareReady() when ready != null:
return ready(_that.prepared);case NativeScreenShareFailed() when failed != null:
return failed(_that.error);case _:
  return null;

}
}

}

/// @nodoc


class NativeScreenShareIdle implements NativeScreenShareState {
  const NativeScreenShareIdle();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is NativeScreenShareIdle);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'NativeScreenShareState.idle()';
}


}




/// @nodoc


class NativeScreenSharePreparing implements NativeScreenShareState {
  const NativeScreenSharePreparing();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is NativeScreenSharePreparing);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'NativeScreenShareState.preparing()';
}


}




/// @nodoc


class NativeScreenShareReady implements NativeScreenShareState {
  const NativeScreenShareReady(this.prepared);
  

 final  PreparedScreenShare prepared;

/// Create a copy of NativeScreenShareState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NativeScreenShareReadyCopyWith<NativeScreenShareReady> get copyWith => _$NativeScreenShareReadyCopyWithImpl<NativeScreenShareReady>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is NativeScreenShareReady&&(identical(other.prepared, prepared) || other.prepared == prepared));
}


@override
int get hashCode {
    return Object.hash(runtimeType,prepared);
}

@override
String toString() {
    return 'NativeScreenShareState.ready(prepared: $prepared)';
}


}

/// @nodoc
abstract mixin class $NativeScreenShareReadyCopyWith<$Res> implements $NativeScreenShareStateCopyWith<$Res> {
  factory $NativeScreenShareReadyCopyWith(NativeScreenShareReady value, $Res Function(NativeScreenShareReady) _then) = _$NativeScreenShareReadyCopyWithImpl;
@useResult
$Res call({
 PreparedScreenShare prepared
});




}
/// @nodoc
class _$NativeScreenShareReadyCopyWithImpl<$Res>
    implements $NativeScreenShareReadyCopyWith<$Res> {
  _$NativeScreenShareReadyCopyWithImpl(this._self, this._then);

  final NativeScreenShareReady _self;
  final $Res Function(NativeScreenShareReady) _then;

/// Create a copy of NativeScreenShareState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? prepared = null,}) {
  return _then(NativeScreenShareReady(
null == prepared ? _self.prepared : prepared // ignore: cast_nullable_to_non_nullable
as PreparedScreenShare,
  ));
}


}

/// @nodoc


class NativeScreenShareFailed implements NativeScreenShareState {
  const NativeScreenShareFailed(this.error);
  

 final  Object error;

/// Create a copy of NativeScreenShareState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NativeScreenShareFailedCopyWith<NativeScreenShareFailed> get copyWith => _$NativeScreenShareFailedCopyWithImpl<NativeScreenShareFailed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is NativeScreenShareFailed&&const DeepCollectionEquality().equals(other.error, error));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(error));
}

@override
String toString() {
    return 'NativeScreenShareState.failed(error: $error)';
}


}

/// @nodoc
abstract mixin class $NativeScreenShareFailedCopyWith<$Res> implements $NativeScreenShareStateCopyWith<$Res> {
  factory $NativeScreenShareFailedCopyWith(NativeScreenShareFailed value, $Res Function(NativeScreenShareFailed) _then) = _$NativeScreenShareFailedCopyWithImpl;
@useResult
$Res call({
 Object error
});




}
/// @nodoc
class _$NativeScreenShareFailedCopyWithImpl<$Res>
    implements $NativeScreenShareFailedCopyWith<$Res> {
  _$NativeScreenShareFailedCopyWithImpl(this._self, this._then);

  final NativeScreenShareFailed _self;
  final $Res Function(NativeScreenShareFailed) _then;

/// Create a copy of NativeScreenShareState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? error = null,}) {
  return _then(NativeScreenShareFailed(
null == error ? _self.error : error ,
  ));
}


}

/// @nodoc
mixin _$ScreenSharePickerState {


/// Create a copy of ScreenSharePickerState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ScreenSharePickerStateCopyWith<ScreenSharePickerState> get copyWith => _$ScreenSharePickerStateCopyWithImpl<ScreenSharePickerState>(this as ScreenSharePickerState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ScreenSharePickerState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ScreenSharePickerState&&(identical(other.sourcesState, _this.sourcesState) || other.sourcesState == _this.sourcesState)&&(identical(other.nativeState, _this.nativeState) || other.nativeState == _this.nativeState)&&(identical(other.windowsTab, _this.windowsTab) || other.windowsTab == _this.windowsTab)&&(identical(other.whipTab, _this.whipTab) || other.whipTab == _this.whipTab)&&(identical(other.selected, _this.selected) || other.selected == _this.selected));
}


@override
int get hashCode {
  final _this = this as ScreenSharePickerState;
  return Object.hash(runtimeType,_this.sourcesState,_this.nativeState,_this.windowsTab,_this.whipTab,_this.selected);
}

@override
String toString() {
  final _this = this as ScreenSharePickerState;
  return 'ScreenSharePickerState(sourcesState: ${_this.sourcesState}, nativeState: ${_this.nativeState}, windowsTab: ${_this.windowsTab}, whipTab: ${_this.whipTab}, selected: ${_this.selected})';
}


}

/// @nodoc
abstract mixin class $ScreenSharePickerStateCopyWith<$Res>  {
  factory $ScreenSharePickerStateCopyWith(ScreenSharePickerState value, $Res Function(ScreenSharePickerState) _then) = _$ScreenSharePickerStateCopyWithImpl;
@useResult
$Res call({
 ScreenShareSourcesState sourcesState, NativeScreenShareState nativeState, bool windowsTab, bool whipTab, VoiceScreenShareSource? selected
});


$ScreenShareSourcesStateCopyWith<$Res> get sourcesState;$NativeScreenShareStateCopyWith<$Res> get nativeState;$VoiceScreenShareSourceCopyWith<$Res>? get selected;

}
/// @nodoc
class _$ScreenSharePickerStateCopyWithImpl<$Res>
    implements $ScreenSharePickerStateCopyWith<$Res> {
  _$ScreenSharePickerStateCopyWithImpl(this._self, this._then);

  final ScreenSharePickerState _self;
  final $Res Function(ScreenSharePickerState) _then;

/// Create a copy of ScreenSharePickerState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? sourcesState = null,Object? nativeState = null,Object? windowsTab = null,Object? whipTab = null,Object? selected = freezed,}) {
  return _then(ScreenSharePickerState(
sourcesState: null == sourcesState ? _self.sourcesState : sourcesState // ignore: cast_nullable_to_non_nullable
as ScreenShareSourcesState,nativeState: null == nativeState ? _self.nativeState : nativeState // ignore: cast_nullable_to_non_nullable
as NativeScreenShareState,windowsTab: null == windowsTab ? _self.windowsTab : windowsTab // ignore: cast_nullable_to_non_nullable
as bool,whipTab: null == whipTab ? _self.whipTab : whipTab // ignore: cast_nullable_to_non_nullable
as bool,selected: freezed == selected ? _self.selected : selected // ignore: cast_nullable_to_non_nullable
as VoiceScreenShareSource?,
  ));
}
/// Create a copy of ScreenSharePickerState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ScreenShareSourcesStateCopyWith<$Res> get sourcesState {
  
  return $ScreenShareSourcesStateCopyWith<$Res>(_self.sourcesState, (value) {
    return _then(_self.copyWith(sourcesState: value));
  });
}/// Create a copy of ScreenSharePickerState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$NativeScreenShareStateCopyWith<$Res> get nativeState {
  
  return $NativeScreenShareStateCopyWith<$Res>(_self.nativeState, (value) {
    return _then(_self.copyWith(nativeState: value));
  });
}/// Create a copy of ScreenSharePickerState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$VoiceScreenShareSourceCopyWith<$Res>? get selected {
    if (_self.selected == null) {
    return null;
  }

  return $VoiceScreenShareSourceCopyWith<$Res>(_self.selected!, (value) {
    return _then(_self.copyWith(selected: value));
  });
}
}


/// Adds pattern-matching-related methods to [ScreenSharePickerState].
extension ScreenSharePickerStatePatterns on ScreenSharePickerState {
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
