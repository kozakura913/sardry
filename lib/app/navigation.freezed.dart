// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'navigation.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$NavLocation {


/// Create a copy of NavLocation
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NavLocationCopyWith<NavLocation> get copyWith => _$NavLocationCopyWithImpl<NavLocation>(this as NavLocation, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as NavLocation;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is NavLocation&&(identical(other.spaceId, _this.spaceId) || other.spaceId == _this.spaceId)&&(identical(other.roomId, _this.roomId) || other.roomId == _this.roomId)&&(identical(other.mainView, _this.mainView) || other.mainView == _this.mainView));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as NavLocation;
  return Object.hash(runtimeType,_this.spaceId,_this.roomId,_this.mainView);
}

@override
String toString() {
  final _this = this as NavLocation;
  return 'NavLocation(spaceId: ${_this.spaceId}, roomId: ${_this.roomId}, mainView: ${_this.mainView})';
}


}

/// @nodoc
abstract mixin class $NavLocationCopyWith<$Res>  {
  factory $NavLocationCopyWith(NavLocation value, $Res Function(NavLocation) _then) = _$NavLocationCopyWithImpl;
@useResult
$Res call({
 String? spaceId, String? roomId, MainView mainView
});




}
/// @nodoc
class _$NavLocationCopyWithImpl<$Res>
    implements $NavLocationCopyWith<$Res> {
  _$NavLocationCopyWithImpl(this._self, this._then);

  final NavLocation _self;
  final $Res Function(NavLocation) _then;

/// Create a copy of NavLocation
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? spaceId = freezed,Object? roomId = freezed,Object? mainView = null,}) {
  return _then(NavLocation(
spaceId: freezed == spaceId ? _self.spaceId : spaceId // ignore: cast_nullable_to_non_nullable
as String?,roomId: freezed == roomId ? _self.roomId : roomId // ignore: cast_nullable_to_non_nullable
as String?,mainView: null == mainView ? _self.mainView : mainView // ignore: cast_nullable_to_non_nullable
as MainView,
  ));
}

}


/// Adds pattern-matching-related methods to [NavLocation].
extension NavLocationPatterns on NavLocation {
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
mixin _$NavState {


/// Create a copy of NavState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NavStateCopyWith<NavState> get copyWith => _$NavStateCopyWithImpl<NavState>(this as NavState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as NavState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is NavState&&(identical(other.spaceId, _this.spaceId) || other.spaceId == _this.spaceId)&&(identical(other.roomId, _this.roomId) || other.roomId == _this.roomId)&&(identical(other.mainView, _this.mainView) || other.mainView == _this.mainView)&&(identical(other.threadRootId, _this.threadRootId) || other.threadRootId == _this.threadRootId)&&(identical(other.rightPanel, _this.rightPanel) || other.rightPanel == _this.rightPanel)&&(identical(other.showRightPanel, _this.showRightPanel) || other.showRightPanel == _this.showRightPanel)&&(identical(other.showVoiceChatPane, _this.showVoiceChatPane) || other.showVoiceChatPane == _this.showVoiceChatPane)&&(identical(other.voiceChatPaneWidth, _this.voiceChatPaneWidth) || other.voiceChatPaneWidth == _this.voiceChatPaneWidth)&&const DeepCollectionEquality().equals(other.lastRoomBySpace, _this.lastRoomBySpace)&&const DeepCollectionEquality().equals(other.lastViewBySpace, _this.lastViewBySpace));
}


@override
int get hashCode {
  final _this = this as NavState;
  return Object.hash(runtimeType,_this.spaceId,_this.roomId,_this.mainView,_this.threadRootId,_this.rightPanel,_this.showRightPanel,_this.showVoiceChatPane,_this.voiceChatPaneWidth,const DeepCollectionEquality().hash(_this.lastRoomBySpace),const DeepCollectionEquality().hash(_this.lastViewBySpace));
}

@override
String toString() {
  final _this = this as NavState;
  return 'NavState(spaceId: ${_this.spaceId}, roomId: ${_this.roomId}, mainView: ${_this.mainView}, threadRootId: ${_this.threadRootId}, rightPanel: ${_this.rightPanel}, showRightPanel: ${_this.showRightPanel}, showVoiceChatPane: ${_this.showVoiceChatPane}, voiceChatPaneWidth: ${_this.voiceChatPaneWidth}, lastRoomBySpace: ${_this.lastRoomBySpace}, lastViewBySpace: ${_this.lastViewBySpace})';
}


}

/// @nodoc
abstract mixin class $NavStateCopyWith<$Res>  {
  factory $NavStateCopyWith(NavState value, $Res Function(NavState) _then) = _$NavStateCopyWithImpl;
@useResult
$Res call({
 String? spaceId, String? roomId, MainView mainView, String? threadRootId, RightPanel rightPanel, bool showRightPanel, bool showVoiceChatPane, double voiceChatPaneWidth, Map<String, String> lastRoomBySpace, Map<String, MainView> lastViewBySpace
});




}
/// @nodoc
class _$NavStateCopyWithImpl<$Res>
    implements $NavStateCopyWith<$Res> {
  _$NavStateCopyWithImpl(this._self, this._then);

  final NavState _self;
  final $Res Function(NavState) _then;

/// Create a copy of NavState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? spaceId = freezed,Object? roomId = freezed,Object? mainView = null,Object? threadRootId = freezed,Object? rightPanel = null,Object? showRightPanel = null,Object? showVoiceChatPane = null,Object? voiceChatPaneWidth = null,Object? lastRoomBySpace = null,Object? lastViewBySpace = null,}) {
  return _then(NavState(
spaceId: freezed == spaceId ? _self.spaceId : spaceId // ignore: cast_nullable_to_non_nullable
as String?,roomId: freezed == roomId ? _self.roomId : roomId // ignore: cast_nullable_to_non_nullable
as String?,mainView: null == mainView ? _self.mainView : mainView // ignore: cast_nullable_to_non_nullable
as MainView,threadRootId: freezed == threadRootId ? _self.threadRootId : threadRootId // ignore: cast_nullable_to_non_nullable
as String?,rightPanel: null == rightPanel ? _self.rightPanel : rightPanel // ignore: cast_nullable_to_non_nullable
as RightPanel,showRightPanel: null == showRightPanel ? _self.showRightPanel : showRightPanel // ignore: cast_nullable_to_non_nullable
as bool,showVoiceChatPane: null == showVoiceChatPane ? _self.showVoiceChatPane : showVoiceChatPane // ignore: cast_nullable_to_non_nullable
as bool,voiceChatPaneWidth: null == voiceChatPaneWidth ? _self.voiceChatPaneWidth : voiceChatPaneWidth // ignore: cast_nullable_to_non_nullable
as double,lastRoomBySpace: null == lastRoomBySpace ? _self.lastRoomBySpace : lastRoomBySpace // ignore: cast_nullable_to_non_nullable
as Map<String, String>,lastViewBySpace: null == lastViewBySpace ? _self.lastViewBySpace : lastViewBySpace // ignore: cast_nullable_to_non_nullable
as Map<String, MainView>,
  ));
}

}


/// Adds pattern-matching-related methods to [NavState].
extension NavStatePatterns on NavState {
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
