// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'composer_ui_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ComposerUiState {


/// Create a copy of ComposerUiState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ComposerUiStateCopyWith<ComposerUiState> get copyWith => _$ComposerUiStateCopyWithImpl<ComposerUiState>(this as ComposerUiState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ComposerUiState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ComposerUiState&&const DeepCollectionEquality().equals(other.pending, _this.pending)&&(identical(other.dragging, _this.dragging) || other.dragging == _this.dragging)&&(identical(other.sending, _this.sending) || other.sending == _this.sending)&&const DeepCollectionEquality().equals(other.mentionCandidates, _this.mentionCandidates)&&(identical(other.mentionIndex, _this.mentionIndex) || other.mentionIndex == _this.mentionIndex));
}


@override
int get hashCode {
  final _this = this as ComposerUiState;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.pending),_this.dragging,_this.sending,const DeepCollectionEquality().hash(_this.mentionCandidates),_this.mentionIndex);
}

@override
String toString() {
  final _this = this as ComposerUiState;
  return 'ComposerUiState(pending: ${_this.pending}, dragging: ${_this.dragging}, sending: ${_this.sending}, mentionCandidates: ${_this.mentionCandidates}, mentionIndex: ${_this.mentionIndex})';
}


}

/// @nodoc
abstract mixin class $ComposerUiStateCopyWith<$Res>  {
  factory $ComposerUiStateCopyWith(ComposerUiState value, $Res Function(ComposerUiState) _then) = _$ComposerUiStateCopyWithImpl;
@useResult
$Res call({
 List<PendingFile> pending, bool dragging, bool sending, List<MentionCandidate> mentionCandidates, int mentionIndex
});




}
/// @nodoc
class _$ComposerUiStateCopyWithImpl<$Res>
    implements $ComposerUiStateCopyWith<$Res> {
  _$ComposerUiStateCopyWithImpl(this._self, this._then);

  final ComposerUiState _self;
  final $Res Function(ComposerUiState) _then;

/// Create a copy of ComposerUiState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? pending = null,Object? dragging = null,Object? sending = null,Object? mentionCandidates = null,Object? mentionIndex = null,}) {
  return _then(ComposerUiState(
pending: null == pending ? _self.pending : pending // ignore: cast_nullable_to_non_nullable
as List<PendingFile>,dragging: null == dragging ? _self.dragging : dragging // ignore: cast_nullable_to_non_nullable
as bool,sending: null == sending ? _self.sending : sending // ignore: cast_nullable_to_non_nullable
as bool,mentionCandidates: null == mentionCandidates ? _self.mentionCandidates : mentionCandidates // ignore: cast_nullable_to_non_nullable
as List<MentionCandidate>,mentionIndex: null == mentionIndex ? _self.mentionIndex : mentionIndex // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [ComposerUiState].
extension ComposerUiStatePatterns on ComposerUiState {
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
