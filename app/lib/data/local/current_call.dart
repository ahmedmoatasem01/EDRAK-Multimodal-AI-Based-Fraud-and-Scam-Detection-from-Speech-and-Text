import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';

/// The call that runs on this phone now. There is never more than one.
class CurrentCall {
  const CurrentCall({
    required this.number,
    required this.conversationId,
    required this.incoming,
    this.callId,
    this.state = CallState.ringing,
    this.checked = false,
    this.connectedAt,
    this.endReason,
    this.speaker = false,
    this.muted = false,
    this.offline = false,
    this.deaf = false,
    this.warning,
    this.hidden = false,
    this.noticeOk = false,
    this.reconnecting = false,
    this.noticeAgain = false,
  });

  /// Stays the same from the first moment on. The server gives [callId] a little later.
  final int number;
  final String? callId;
  final String conversationId;
  final bool incoming;
  final CallState state;

  /// The server checks the words of this call now (rule R10).
  final bool checked;
  final DateTime? connectedAt;
  final EndReason? endReason;
  final bool speaker;
  final bool muted;

  /// It could not start, because there is no connection.
  final bool offline;

  /// It ended here, because the phone does not let EDRAK use the microphone.
  final bool deaf;

  /// The last warning that came during this call. The page keeps its colours until the end.
  final Decision? warning;

  /// The person closed the card of [warning]. Its bar stays.
  final bool hidden;

  /// The person said yes to the notice of rule R3.
  final bool noticeOk;

  /// The connection broke while they talk.
  final bool reconnecting;

  /// The text of the notice shows for a few seconds without a question.
  final bool noticeAgain;

  bool get over => state == CallState.ended;

  /// My own call that waits for my answer to the notice. The server and the other person know nothing of it.
  bool get notStarted => !incoming && !noticeOk && callId == null && !over;

  /// The caller is asked before the ringing starts, the other person after answering (rule R2).
  bool get noticeOpen =>
      notStarted || incoming && !noticeOk && state == CallState.answered;

  CurrentCall copyWith({
    String? callId,
    CallState? state,
    bool? checked,
    DateTime? connectedAt,
    EndReason? endReason,
    bool? speaker,
    bool? muted,
    bool? offline,
    bool? deaf,
    Decision? warning,
    bool? hidden,
    bool? noticeOk,
    bool? reconnecting,
    bool? noticeAgain,
  }) => CurrentCall(
    number: number,
    conversationId: conversationId,
    incoming: incoming,
    callId: callId ?? this.callId,
    state: state ?? this.state,
    checked: checked ?? this.checked,
    connectedAt: connectedAt ?? this.connectedAt,
    endReason: endReason ?? this.endReason,
    speaker: speaker ?? this.speaker,
    muted: muted ?? this.muted,
    offline: offline ?? this.offline,
    deaf: deaf ?? this.deaf,
    warning: warning ?? this.warning,
    hidden: hidden ?? this.hidden,
    noticeOk: noticeOk ?? this.noticeOk,
    reconnecting: reconnecting ?? this.reconnecting,
    noticeAgain: noticeAgain ?? this.noticeAgain,
  );
}
