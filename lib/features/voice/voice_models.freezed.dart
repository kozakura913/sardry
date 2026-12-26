// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'voice_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$VoiceParticipant {


/// Create a copy of VoiceParticipant
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VoiceParticipantCopyWith<VoiceParticipant> get copyWith => _$VoiceParticipantCopyWithImpl<VoiceParticipant>(this as VoiceParticipant, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as VoiceParticipant;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is VoiceParticipant&&(identical(other.userId, _this.userId) || other.userId == _this.userId)&&(identical(other.deviceId, _this.deviceId) || other.deviceId == _this.deviceId)&&(identical(other.displayName, _this.displayName) || other.displayName == _this.displayName)&&(identical(other.avatarUrl, _this.avatarUrl) || other.avatarUrl == _this.avatarUrl)&&(identical(other.isLocal, _this.isLocal) || other.isLocal == _this.isLocal)&&(identical(other.isSpeaking, _this.isSpeaking) || other.isSpeaking == _this.isSpeaking)&&(identical(other.isMuted, _this.isMuted) || other.isMuted == _this.isMuted)&&(identical(other.isDeafened, _this.isDeafened) || other.isDeafened == _this.isDeafened)&&(identical(other.isStreaming, _this.isStreaming) || other.isStreaming == _this.isStreaming)&&(identical(other.quality, _this.quality) || other.quality == _this.quality)&&(identical(other.volume, _this.volume) || other.volume == _this.volume)&&(identical(other.noiseSuppression, _this.noiseSuppression) || other.noiseSuppression == _this.noiseSuppression));
}


@override
int get hashCode {
  final _this = this as VoiceParticipant;
  return Object.hash(runtimeType,_this.userId,_this.deviceId,_this.displayName,_this.avatarUrl,_this.isLocal,_this.isSpeaking,_this.isMuted,_this.isDeafened,_this.isStreaming,_this.quality,_this.volume,_this.noiseSuppression);
}



}

/// @nodoc
abstract mixin class $VoiceParticipantCopyWith<$Res>  {
  factory $VoiceParticipantCopyWith(VoiceParticipant value, $Res Function(VoiceParticipant) _then) = _$VoiceParticipantCopyWithImpl;
@useResult
$Res call({
 String userId, String deviceId, String displayName, Uri? avatarUrl, bool isLocal, bool isSpeaking, bool isMuted, bool isDeafened, bool isStreaming, VoiceQuality quality, double volume, bool noiseSuppression
});




}
/// @nodoc
class _$VoiceParticipantCopyWithImpl<$Res>
    implements $VoiceParticipantCopyWith<$Res> {
  _$VoiceParticipantCopyWithImpl(this._self, this._then);

  final VoiceParticipant _self;
  final $Res Function(VoiceParticipant) _then;

/// Create a copy of VoiceParticipant
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? userId = null,Object? deviceId = null,Object? displayName = null,Object? avatarUrl = freezed,Object? isLocal = null,Object? isSpeaking = null,Object? isMuted = null,Object? isDeafened = null,Object? isStreaming = null,Object? quality = null,Object? volume = null,Object? noiseSuppression = null,}) {
  return _then(VoiceParticipant(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,deviceId: null == deviceId ? _self.deviceId : deviceId // ignore: cast_nullable_to_non_nullable
as String,displayName: null == displayName ? _self.displayName : displayName // ignore: cast_nullable_to_non_nullable
as String,avatarUrl: freezed == avatarUrl ? _self.avatarUrl : avatarUrl // ignore: cast_nullable_to_non_nullable
as Uri?,isLocal: null == isLocal ? _self.isLocal : isLocal // ignore: cast_nullable_to_non_nullable
as bool,isSpeaking: null == isSpeaking ? _self.isSpeaking : isSpeaking // ignore: cast_nullable_to_non_nullable
as bool,isMuted: null == isMuted ? _self.isMuted : isMuted // ignore: cast_nullable_to_non_nullable
as bool,isDeafened: null == isDeafened ? _self.isDeafened : isDeafened // ignore: cast_nullable_to_non_nullable
as bool,isStreaming: null == isStreaming ? _self.isStreaming : isStreaming // ignore: cast_nullable_to_non_nullable
as bool,quality: null == quality ? _self.quality : quality // ignore: cast_nullable_to_non_nullable
as VoiceQuality,volume: null == volume ? _self.volume : volume // ignore: cast_nullable_to_non_nullable
as double,noiseSuppression: null == noiseSuppression ? _self.noiseSuppression : noiseSuppression // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [VoiceParticipant].
extension VoiceParticipantPatterns on VoiceParticipant {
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
mixin _$VoiceVideoStream {


/// Create a copy of VoiceVideoStream
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VoiceVideoStreamCopyWith<VoiceVideoStream> get copyWith => _$VoiceVideoStreamCopyWithImpl<VoiceVideoStream>(this as VoiceVideoStream, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as VoiceVideoStream;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is VoiceVideoStream&&(identical(other.streamId, _this.streamId) || other.streamId == _this.streamId)&&(identical(other.userId, _this.userId) || other.userId == _this.userId)&&(identical(other.deviceId, _this.deviceId) || other.deviceId == _this.deviceId)&&(identical(other.displayName, _this.displayName) || other.displayName == _this.displayName)&&(identical(other.avatarUrl, _this.avatarUrl) || other.avatarUrl == _this.avatarUrl)&&(identical(other.source, _this.source) || other.source == _this.source)&&(identical(other.trackId, _this.trackId) || other.trackId == _this.trackId)&&(identical(other.isLocal, _this.isLocal) || other.isLocal == _this.isLocal)&&(identical(other.cameraFacing, _this.cameraFacing) || other.cameraFacing == _this.cameraFacing)&&(identical(other.hasAudio, _this.hasAudio) || other.hasAudio == _this.hasAudio)&&(identical(other.isAudioMuted, _this.isAudioMuted) || other.isAudioMuted == _this.isAudioMuted)&&(identical(other.audioVolume, _this.audioVolume) || other.audioVolume == _this.audioVolume));
}


@override
int get hashCode {
  final _this = this as VoiceVideoStream;
  return Object.hash(runtimeType,_this.streamId,_this.userId,_this.deviceId,_this.displayName,_this.avatarUrl,_this.source,_this.trackId,_this.isLocal,_this.cameraFacing,_this.hasAudio,_this.isAudioMuted,_this.audioVolume);
}



}

/// @nodoc
abstract mixin class $VoiceVideoStreamCopyWith<$Res>  {
  factory $VoiceVideoStreamCopyWith(VoiceVideoStream value, $Res Function(VoiceVideoStream) _then) = _$VoiceVideoStreamCopyWithImpl;
@useResult
$Res call({
 String streamId, String userId, String deviceId, String displayName, VoiceVideoSource source, String? trackId, Uri? avatarUrl, bool hasAudio, bool isAudioMuted, double audioVolume, bool isLocal, VoiceCameraFacing? cameraFacing
});




}
/// @nodoc
class _$VoiceVideoStreamCopyWithImpl<$Res>
    implements $VoiceVideoStreamCopyWith<$Res> {
  _$VoiceVideoStreamCopyWithImpl(this._self, this._then);

  final VoiceVideoStream _self;
  final $Res Function(VoiceVideoStream) _then;

/// Create a copy of VoiceVideoStream
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? streamId = null,Object? userId = null,Object? deviceId = null,Object? displayName = null,Object? source = null,Object? trackId = freezed,Object? avatarUrl = freezed,Object? hasAudio = null,Object? isAudioMuted = null,Object? audioVolume = null,Object? isLocal = null,Object? cameraFacing = freezed,}) {
  return _then(VoiceVideoStream(
streamId: null == streamId ? _self.streamId : streamId // ignore: cast_nullable_to_non_nullable
as String,userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,deviceId: null == deviceId ? _self.deviceId : deviceId // ignore: cast_nullable_to_non_nullable
as String,displayName: null == displayName ? _self.displayName : displayName // ignore: cast_nullable_to_non_nullable
as String,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as VoiceVideoSource,trackId: freezed == trackId ? _self.trackId : trackId // ignore: cast_nullable_to_non_nullable
as String?,avatarUrl: freezed == avatarUrl ? _self.avatarUrl : avatarUrl // ignore: cast_nullable_to_non_nullable
as Uri?,hasAudio: null == hasAudio ? _self.hasAudio : hasAudio // ignore: cast_nullable_to_non_nullable
as bool,isAudioMuted: null == isAudioMuted ? _self.isAudioMuted : isAudioMuted // ignore: cast_nullable_to_non_nullable
as bool,audioVolume: null == audioVolume ? _self.audioVolume : audioVolume // ignore: cast_nullable_to_non_nullable
as double,isLocal: null == isLocal ? _self.isLocal : isLocal // ignore: cast_nullable_to_non_nullable
as bool,cameraFacing: freezed == cameraFacing ? _self.cameraFacing : cameraFacing // ignore: cast_nullable_to_non_nullable
as VoiceCameraFacing?,
  ));
}

}


/// Adds pattern-matching-related methods to [VoiceVideoStream].
extension VoiceVideoStreamPatterns on VoiceVideoStream {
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
mixin _$VoiceScreenShareSource {


/// Create a copy of VoiceScreenShareSource
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VoiceScreenShareSourceCopyWith<VoiceScreenShareSource> get copyWith => _$VoiceScreenShareSourceCopyWithImpl<VoiceScreenShareSource>(this as VoiceScreenShareSource, _$identity);







}

/// @nodoc
abstract mixin class $VoiceScreenShareSourceCopyWith<$Res>  {
  factory $VoiceScreenShareSourceCopyWith(VoiceScreenShareSource value, $Res Function(VoiceScreenShareSource) _then) = _$VoiceScreenShareSourceCopyWithImpl;
@useResult
$Res call({
 String id, String name, bool isWindow, Uint8List? thumbnail
});




}
/// @nodoc
class _$VoiceScreenShareSourceCopyWithImpl<$Res>
    implements $VoiceScreenShareSourceCopyWith<$Res> {
  _$VoiceScreenShareSourceCopyWithImpl(this._self, this._then);

  final VoiceScreenShareSource _self;
  final $Res Function(VoiceScreenShareSource) _then;

/// Create a copy of VoiceScreenShareSource
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? isWindow = null,Object? thumbnail = freezed,}) {
  return _then(VoiceScreenShareSource(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,isWindow: null == isWindow ? _self.isWindow : isWindow // ignore: cast_nullable_to_non_nullable
as bool,thumbnail: freezed == thumbnail ? _self.thumbnail : thumbnail // ignore: cast_nullable_to_non_nullable
as Uint8List?,
  ));
}

}


/// Adds pattern-matching-related methods to [VoiceScreenShareSource].
extension VoiceScreenShareSourcePatterns on VoiceScreenShareSource {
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
mixin _$VoiceCallState {


/// Create a copy of VoiceCallState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VoiceCallStateCopyWith<VoiceCallState> get copyWith => _$VoiceCallStateCopyWithImpl<VoiceCallState>(this as VoiceCallState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as VoiceCallState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is VoiceCallState&&(identical(other.roomId, _this.roomId) || other.roomId == _this.roomId)&&(identical(other.status, _this.status) || other.status == _this.status)&&const DeepCollectionEquality().equals(other.participants, _this.participants)&&const DeepCollectionEquality().equals(other.videoStreams, _this.videoStreams)&&const DeepCollectionEquality().equals(other.watchedStreamIds, _this.watchedStreamIds)&&const DeepCollectionEquality().equals(other.minimizedStreamIds, _this.minimizedStreamIds)&&(identical(other.selfMuted, _this.selfMuted) || other.selfMuted == _this.selfMuted)&&(identical(other.selfDeafened, _this.selfDeafened) || other.selfDeafened == _this.selfDeafened)&&(identical(other.inputMode, _this.inputMode) || other.inputMode == _this.inputMode)&&(identical(other.pttPressed, _this.pttPressed) || other.pttPressed == _this.pttPressed)&&(identical(other.transmitting, _this.transmitting) || other.transmitting == _this.transmitting)&&(identical(other.e2ee, _this.e2ee) || other.e2ee == _this.e2ee)&&(identical(other.cameraEnabled, _this.cameraEnabled) || other.cameraEnabled == _this.cameraEnabled)&&(identical(other.cameraBusy, _this.cameraBusy) || other.cameraBusy == _this.cameraBusy)&&(identical(other.cameraFacing, _this.cameraFacing) || other.cameraFacing == _this.cameraFacing)&&(identical(other.screenShareEnabled, _this.screenShareEnabled) || other.screenShareEnabled == _this.screenShareEnabled)&&(identical(other.screenShareBusy, _this.screenShareBusy) || other.screenShareBusy == _this.screenShareBusy)&&(identical(other.screenShareSourceName, _this.screenShareSourceName) || other.screenShareSourceName == _this.screenShareSourceName)&&(identical(other.latencyMs, _this.latencyMs) || other.latencyMs == _this.latencyMs)&&(identical(other.error, _this.error) || other.error == _this.error));
}


@override
int get hashCode {
  final _this = this as VoiceCallState;
  return Object.hashAll([runtimeType,_this.roomId,_this.status,const DeepCollectionEquality().hash(_this.participants),const DeepCollectionEquality().hash(_this.videoStreams),const DeepCollectionEquality().hash(_this.watchedStreamIds),const DeepCollectionEquality().hash(_this.minimizedStreamIds),_this.selfMuted,_this.selfDeafened,_this.inputMode,_this.pttPressed,_this.transmitting,_this.e2ee,_this.cameraEnabled,_this.cameraBusy,_this.cameraFacing,_this.screenShareEnabled,_this.screenShareBusy,_this.screenShareSourceName,_this.latencyMs,_this.error]);
}

@override
String toString() {
  final _this = this as VoiceCallState;
  return 'VoiceCallState(roomId: ${_this.roomId}, status: ${_this.status}, participants: ${_this.participants}, videoStreams: ${_this.videoStreams}, watchedStreamIds: ${_this.watchedStreamIds}, minimizedStreamIds: ${_this.minimizedStreamIds}, selfMuted: ${_this.selfMuted}, selfDeafened: ${_this.selfDeafened}, inputMode: ${_this.inputMode}, pttPressed: ${_this.pttPressed}, transmitting: ${_this.transmitting}, e2ee: ${_this.e2ee}, cameraEnabled: ${_this.cameraEnabled}, cameraBusy: ${_this.cameraBusy}, cameraFacing: ${_this.cameraFacing}, screenShareEnabled: ${_this.screenShareEnabled}, screenShareBusy: ${_this.screenShareBusy}, screenShareSourceName: ${_this.screenShareSourceName}, latencyMs: ${_this.latencyMs}, error: ${_this.error})';
}


}

/// @nodoc
abstract mixin class $VoiceCallStateCopyWith<$Res>  {
  factory $VoiceCallStateCopyWith(VoiceCallState value, $Res Function(VoiceCallState) _then) = _$VoiceCallStateCopyWithImpl;
@useResult
$Res call({
 String? roomId, VoiceConnectionStatus status, List<VoiceParticipant> participants, List<VoiceVideoStream> videoStreams, Set<String> watchedStreamIds, Set<String> minimizedStreamIds, bool selfMuted, bool selfDeafened, VoiceInputMode inputMode, bool pttPressed, bool transmitting, bool e2ee, bool cameraEnabled, bool cameraBusy, VoiceCameraFacing cameraFacing, bool screenShareEnabled, bool screenShareBusy, String? screenShareSourceName, int? latencyMs, String? error
});




}
/// @nodoc
class _$VoiceCallStateCopyWithImpl<$Res>
    implements $VoiceCallStateCopyWith<$Res> {
  _$VoiceCallStateCopyWithImpl(this._self, this._then);

  final VoiceCallState _self;
  final $Res Function(VoiceCallState) _then;

/// Create a copy of VoiceCallState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? roomId = freezed,Object? status = null,Object? participants = null,Object? videoStreams = null,Object? watchedStreamIds = null,Object? minimizedStreamIds = null,Object? selfMuted = null,Object? selfDeafened = null,Object? inputMode = null,Object? pttPressed = null,Object? transmitting = null,Object? e2ee = null,Object? cameraEnabled = null,Object? cameraBusy = null,Object? cameraFacing = null,Object? screenShareEnabled = null,Object? screenShareBusy = null,Object? screenShareSourceName = freezed,Object? latencyMs = freezed,Object? error = freezed,}) {
  return _then(VoiceCallState(
roomId: freezed == roomId ? _self.roomId : roomId // ignore: cast_nullable_to_non_nullable
as String?,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as VoiceConnectionStatus,participants: null == participants ? _self.participants : participants // ignore: cast_nullable_to_non_nullable
as List<VoiceParticipant>,videoStreams: null == videoStreams ? _self.videoStreams : videoStreams // ignore: cast_nullable_to_non_nullable
as List<VoiceVideoStream>,watchedStreamIds: null == watchedStreamIds ? _self.watchedStreamIds : watchedStreamIds // ignore: cast_nullable_to_non_nullable
as Set<String>,minimizedStreamIds: null == minimizedStreamIds ? _self.minimizedStreamIds : minimizedStreamIds // ignore: cast_nullable_to_non_nullable
as Set<String>,selfMuted: null == selfMuted ? _self.selfMuted : selfMuted // ignore: cast_nullable_to_non_nullable
as bool,selfDeafened: null == selfDeafened ? _self.selfDeafened : selfDeafened // ignore: cast_nullable_to_non_nullable
as bool,inputMode: null == inputMode ? _self.inputMode : inputMode // ignore: cast_nullable_to_non_nullable
as VoiceInputMode,pttPressed: null == pttPressed ? _self.pttPressed : pttPressed // ignore: cast_nullable_to_non_nullable
as bool,transmitting: null == transmitting ? _self.transmitting : transmitting // ignore: cast_nullable_to_non_nullable
as bool,e2ee: null == e2ee ? _self.e2ee : e2ee // ignore: cast_nullable_to_non_nullable
as bool,cameraEnabled: null == cameraEnabled ? _self.cameraEnabled : cameraEnabled // ignore: cast_nullable_to_non_nullable
as bool,cameraBusy: null == cameraBusy ? _self.cameraBusy : cameraBusy // ignore: cast_nullable_to_non_nullable
as bool,cameraFacing: null == cameraFacing ? _self.cameraFacing : cameraFacing // ignore: cast_nullable_to_non_nullable
as VoiceCameraFacing,screenShareEnabled: null == screenShareEnabled ? _self.screenShareEnabled : screenShareEnabled // ignore: cast_nullable_to_non_nullable
as bool,screenShareBusy: null == screenShareBusy ? _self.screenShareBusy : screenShareBusy // ignore: cast_nullable_to_non_nullable
as bool,screenShareSourceName: freezed == screenShareSourceName ? _self.screenShareSourceName : screenShareSourceName // ignore: cast_nullable_to_non_nullable
as String?,latencyMs: freezed == latencyMs ? _self.latencyMs : latencyMs // ignore: cast_nullable_to_non_nullable
as int?,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [VoiceCallState].
extension VoiceCallStatePatterns on VoiceCallState {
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
