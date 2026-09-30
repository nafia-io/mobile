import 'dart:async';

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/transaction.dart';
import '../services/root_container.dart';

/// A change to one transaction, as a function of whatever copy is holding it.
///
/// **Must be idempotent** (`withTags(x)`, `withKind(k)` — "set it to this" —
/// never "toggle it" or "add one"): the surface that made the edit applies it
/// to its own copy *and* publishes it, so it hears its own edit come back.
typedef TransactionEdit = Transaction Function(Transaction current);

/// One published change: which transaction, and what happened to it.
class TransactionEditEvent {
  final String id;
  final TransactionEdit edit;

  const TransactionEditEvent(this.id, this.edit);
}

/// The one place "this transaction changed" is said, and the one place every
/// holder of a transaction listens.
///
/// A transaction lives in several places at once — the Wallet list, the review
/// deck, an open detail sheet, and whatever a future screen adds — each with
/// its own copy, and each copy is a different *shape* (a list row has no
/// counterpart row, a detail has no `hasNote`, a deck card has its refunds).
/// Broadcasting the **edit**, not a replacement row, is what keeps that true:
/// every holder applies the same change to its own copy, so none of them loses
/// the parts of its shape the others never had.
///
/// **Writing** a change to a transaction anywhere in the app is
/// `ref.read(transactionEditsProvider).publish(id, (t) => t.withTags(ids))`
/// (or [publishTransactionEdit] where there is no `ref`). **Holding** a
/// transaction in state is `listen` from wherever that state is built — see
/// `TransactionsNotifier` and `ReviewQueueNotifier` for the two notifier
/// shapes, and the detail sheet and review card for the widget one. That is
/// the whole integration: a new surface that does both shows up in, and
/// updates, every other one with nothing else to wire.
///
/// It is a *synchronous* broadcast on purpose: two edits published back to
/// back reach every holder in the order they were made, which a
/// state-notifier's coalesced notifications would not promise.
///
/// What it deliberately does not carry: a transaction's *seen* state (that
/// moves cards in and out of the deck and has its own rules — see
/// `ReviewQueueNotifier.setSeen`), and anything about *membership* of a list
/// (a filter deciding a row no longer belongs is the list's own business).
class TransactionEdits {
  final _controller = StreamController<TransactionEditEvent>.broadcast(
    sync: true,
  );

  Stream<TransactionEditEvent> get stream => _controller.stream;

  void publish(String id, TransactionEdit edit) {
    if (_controller.isClosed) return;
    _controller.add(TransactionEditEvent(id, edit));
  }

  void dispose() => _controller.close();
}

final transactionEditsProvider = Provider<TransactionEdits>((ref) {
  final edits = TransactionEdits();
  ref.onDispose(edits.dispose);
  return edits;
});

/// The channel to publish on from code that may outlive the widget it started
/// in — a save that lands after its sheet closed. While [context] is still
/// mounted that is its own scope's channel; afterwards it is the app's, which is
/// the very same container in a running app (`main.dart` hands `rootContainer`
/// to the whole tree) and the only one left to reach.
TransactionEdits transactionEditsFor(BuildContext context) =>
    (context.mounted ? ProviderScope.containerOf(context) : rootContainer).read(
      transactionEditsProvider,
    );

/// Subscribes [onEdit] to every published edit for as long as [ref]'s provider
/// lives — the one line a notifier that holds transactions adds to `build`.
void listenToTransactionEdits(
  Ref ref,
  void Function(TransactionEditEvent event) onEdit,
) {
  final sub = ref.read(transactionEditsProvider).stream.listen(onEdit);
  ref.onDispose(sub.cancel);
}

/// [list] with [edit] applied to the row [id] — the same list, untouched, when
/// [id] isn't in it (a holder that never loaded that transaction has nothing to
/// patch).
List<Transaction> applyTransactionEdit(
  List<Transaction> list,
  String id,
  TransactionEdit edit,
) {
  if (!list.any((t) => t.id == id)) return list;
  return [for (final t in list) t.id == id ? edit(t) : t];
}
