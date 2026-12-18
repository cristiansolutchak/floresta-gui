import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/dash_tokens.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/dash.dart';
import '../../../shared/widgets/status_motion.dart';
import '../domain/node_readiness.dart';
import '../domain/node_status.dart';
import '../domain/peer.dart';
import '../domain/sync_progress.dart';
import '../domain/utreexo_peer.dart';
import 'node_controller.dart';
import 'node_status_banner.dart';
import 'overview_page.dart';
import 'status_labels.dart';
import 'utreexo_peer_controller.dart';

/// Sync: step card, timeline, explanation, background backfill, then what
/// this node verified itself versus what it accepted.
class SyncPage extends ConsumerWidget {
  const SyncPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(nodeControllerProvider);
    final readiness = ref.watch(nodeReadinessProvider);
    return DashPage(
      children: [
        if (readiness.stalledFor case final idle?) ...[
          StalledNotice(status: status, readiness: readiness, idle: idle),
          const SizedBox(height: 16),
        ],
        const NodeStatusBanner(place: BannerPlace.sync),
        const SizedBox(height: 24),
        const _StepCard(),
        const SizedBox(height: 24),
        DashColumns(
          children: [
            const _TimelineCard(),
            _ExplainCard(stalled: readiness.stalledFor != null),
          ],
        ),
        const SizedBox(height: 24),
        const BackfillCard(detailed: true),
        const SizedBox(height: 24),
        _DetailsCard(status),
      ],
    );
  }
}

String _stepSubtitle(SyncProgress p) => switch (p.step) {
  SyncStep.headers => 'Floresta is downloading block headers from its peers.',
  SyncStep.blocks when p.swiftSync != null =>
    'Swift Sync: Floresta is processing blocks from ordinary peers in '
        'parallel, without Utreexo proofs, up to the hints file\'s height.',
  SyncStep.blocks => 'Floresta is currently validating block history.',
  SyncStep.live => 'Floresta is following new blocks as they arrive.',
};

class _StepCard extends ConsumerWidget {
  const _StepCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.dash;
    final p = ref.watch(syncProgressProvider);
    final b = ref.watch(verificationBreakdownProvider);
    final peers = ref.watch(nodeControllerProvider.select((s) => s.peers));
    final ready = peers?.where((x) => x.isReady).toList();
    final counts = ready == null ? null : PeerCounts.of(ready);
    final fraction = p?.fraction;
    final live = p?.step == SyncStep.live;
    final meaning = p == null
        ? 'Needs the node API'
        : fractionMeaning(p, snapshotApplied: b?.snapshotApplied ?? false);

    Widget stat(String label, Widget value) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: DashText.body(context)),
          const SizedBox(height: 2),
          value,
        ],
      ),
    );
    Widget divider() => VerticalDivider(width: 1, color: t.border);
    // Four figures in a row; on a phone, two rows of two, so a label like
    // "Headers Downloaded" is not broken letter by letter.
    Widget figures(List<Widget> four) => Container(
      decoration: BoxDecoration(border: Border.all(color: t.border)),
      child: LayoutBuilder(
        builder: (context, box) {
          Widget line(List<Widget> cells) => IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < cells.length; i++) ...[
                  if (i > 0) divider(),
                  Expanded(child: cells[i]),
                ],
              ],
            ),
          );
          if (box.maxWidth >= 520) return line(four);
          return Column(
            children: [
              line(four.sublist(0, 2)),
              Divider(height: 1, color: t.border),
              line(four.sublist(2)),
            ],
          );
        },
      ),
    );

    return DashCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DashCardHeader(
            asset: DashIcons.syncingIbd,
            title: p == null
                ? 'Waiting for the node'
                : 'Step ${p.step.number}/${SyncStep.values.length} – '
                      '${p.step.title}',
            subtitle: p == null
                ? 'Sync details appear once the node API is reachable.'
                : _stepSubtitle(p),
            trailing: Tooltip(
              message: meaning,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    fraction == null ? '—' : formatPercent1(fraction),
                    style: DashText.big(context),
                  ),
                  if (p != null)
                    Text(
                      'Phase ${p.step.phase}',
                      style: DashText.body(context),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // What the percentage counts, on screen and not only in a tooltip.
          Text(meaning, style: DashText.body(context)),
          const SizedBox(height: 8),
          if (fraction != null)
            DashBar(
              fraction: fraction,
              color: live ? t.successDot : t.warning,
              label: meaning,
            )
          else
            const SizedBox(height: 12),
          const SizedBox(height: 16),
          figures([
            stat(
              p?.leadingStat.label ?? 'Current Height',
              Text(
                p == null ? '—' : formatInt(p.leadingStat.value),
                style: DashText.value(context),
              ),
            ),
            stat(
              'Target Height',
              Text(
                p == null ? '—' : targetText(p),
                style: DashText.value(context),
              ),
            ),
            stat(
              'Blocks Behind',
              Text(
                p == null ? '—' : behindText(p),
                style: DashText.value(
                  context,
                  color: (p?.behind ?? 0) > 0 ? t.warningText : null,
                ),
              ),
            ),
            stat(
              'Active Peers',
              Text.rich(
                TextSpan(
                  text: counts == null ? '—' : '${counts.total}',
                  style: DashText.value(context),
                  children: [
                    if (counts != null)
                      TextSpan(
                        text: '  (${counts.v2} v2 / ${counts.v1} v1)',
                        style: DashText.body(context),
                      ),
                  ],
                ),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

enum _StepState { done, current, pending }

class _TimelineCard extends ConsumerWidget {
  const _TimelineCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(syncProgressProvider);
    final chain = ref.watch(nodeControllerProvider.select((s) => s.chain));
    final working = StatusLabels.isActive(
      StatusLabels.short(
        ref.watch(nodeReadinessProvider),
        ref.watch(nodeControllerProvider),
      ),
    );
    final b = ref.watch(verificationBreakdownProvider);
    _StepState state(SyncStep s) => p == null
        ? _StepState.pending
        : s.index < p.step.index
        ? _StepState.done
        : s == p.step
        ? (s == SyncStep.live ? _StepState.done : _StepState.current)
        : _StepState.pending;

    String text(SyncStep s) {
      final st = state(s);
      return switch (s) {
        SyncStep.headers when st == _StepState.pending =>
          'Starts once the node has peers',
        SyncStep.headers when st == _StepState.done =>
          '${formatInt(chain?.headerHeight ?? 0)} headers downloaded',
        SyncStep.headers when p?.tipKnown == false =>
          '${formatInt(chain?.headerHeight ?? 0)} headers so far, waiting '
              'for peers to report the network tip',
        SyncStep.headers =>
          '${formatInt(chain?.headerHeight ?? 0)} of about '
              '${formatInt(p?.targetHeight ?? 0)} headers',
        SyncStep.blocks when st == _StepState.pending =>
          'Starts after the headers',
        SyncStep.blocks when st == _StepState.done =>
          'Verified up to block ${formatInt(chain?.validatedHeight ?? 0)}',
        SyncStep.blocks when p?.swiftSync != null =>
          'Swift Sync: ${formatInt(p!.swiftSync!.processed)} of '
              '${formatInt(p.swiftSync!.stopHeight ?? 0)} blocks processed, '
              'then Utreexo proofs for the rest',
        SyncStep.blocks =>
          '${formatInt(b?.verifiedByNode ?? 0)} blocks verified by this '
              'node, ${behindText(p!)} to go',
        SyncStep.live when st == _StepState.pending =>
          'Follows new blocks once caught up',
        SyncStep.live => 'Following new blocks as they arrive',
      };
    }

    const titles = {
      SyncStep.headers: 'Block Headers',
      SyncStep.blocks: 'Downloading & Verifying Blocks',
      SyncStep.live: 'Following the tip',
    };

    return DashCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DashCardHeader(icon: Icons.schedule, title: 'Sync Timeline'),
          const SizedBox(height: 24),
          for (final s in SyncStep.values)
            _TimelineStep(
              title: titles[s]!,
              text: text(s),
              state: state(s),
              last: s == SyncStep.values.last,
              working: working,
            ),
        ],
      ),
    );
  }
}

class _TimelineStep extends StatelessWidget {
  const _TimelineStep({
    required this.title,
    required this.text,
    required this.state,
    required this.last,
    required this.working,
  });
  final String title;
  final String text;
  final _StepState state;
  final bool last;

  /// The node is progressing now: the current step's icon turns.
  final bool working;

  @override
  Widget build(BuildContext context) {
    final t = context.dash;
    final icon = switch (state) {
      _StepState.done => Icon(
        Icons.check_circle_outline,
        size: 24,
        color: t.successDot,
      ),
      _StepState.current => SpinningGlyph(
        spinning: working,
        child: Icon(Icons.timelapse, size: 24, color: t.warning),
      ),
      _StepState.pending => Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: t.subtle,
          border: Border.all(color: t.border),
        ),
        child: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: t.border),
        ),
      ),
    };
    final shown = StatusSwap(stateKey: state, child: icon);
    final label = switch (state) {
      _StepState.done => 'done',
      _StepState.current => 'in progress',
      _StepState.pending => 'not started',
    };
    return Semantics(
      label: '$title, $label: $text',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              children: [
                shown,
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: t.border,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 0 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: DashText.body(
                        context,
                        color: state == _StepState.pending
                            ? t.textMuted
                            : t.textPrimary,
                        weight: FontWeight.w500,
                      ),
                    ),
                    Text(text, style: DashText.body(context)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "What is happening?": what the node does now, why, and what comes
/// next, for the current phase. Only claims the app can back with the
/// node's own state; null progress means the node API is not reachable.
({String now, String why, String next}) explainPhase(
  SyncProgress? p, {
  required bool stalled,
}) => switch (p) {
  null => (
    now: 'Floresta is not answering, so the app cannot tell what it is doing.',
    why:
        'Sync details come from the node API, which only answers while the '
        'node runs.',
    next: 'Start the node, or check Logs if it does not start.',
  ),
  _ when stalled => (
    now: 'The node is running but its heights have not changed for a while.',
    why:
        'It needs peers that send the data for the next blocks. The notice '
        'above says what is missing.',
    next:
        'Check Peers and Logs. Progress resumes on its own once peers '
        'send data.',
  ),
  SyncProgress(step: SyncStep.headers) => (
    now: 'Downloading block headers: the short summary of every block.',
    why:
        'Headers show which chain has the most work before any block is '
        'downloaded.',
    next: 'Then Floresta downloads and verifies the blocks themselves.',
  ),
  SyncProgress(step: SyncStep.blocks, swiftSync: _?) => (
    now:
        'Swift Sync is processing blocks from ordinary peers in parallel, '
        'using the hints file.',
    why:
        'The hints let Floresta skip Utreexo proofs for most of the history. '
        'If they do not match the chain, it drops them and uses proofs.',
    next:
        'At the hints file\'s height, Utreexo proofs take over for the most '
        'recent blocks.',
  ),
  SyncProgress(step: SyncStep.blocks) => (
    now:
        'Verifying blocks: each block arrives with a Utreexo proof and is '
        'checked against Bitcoin\'s rules.',
    why:
        'Proofs let the node check every block while keeping only a compact '
        'accumulator, not the whole set of unspent coins.',
    next:
        'Once it reaches the network tip, it follows new blocks as they '
        'arrive.',
  ),
  SyncProgress(step: SyncStep.live) => (
    now: 'Following the tip: each new block is verified as it arrives.',
    why: 'Your wallets get answers from a node that checked the rules itself.',
    next: 'Nothing to wait for. The node keeps up on its own while it runs.',
  ),
};

class _ExplainCard extends ConsumerWidget {
  const _ExplainCard({required this.stalled});

  final bool stalled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(syncProgressProvider);
    final e = explainPhase(p, stalled: stalled);
    Widget line(String label, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: DashText.small(context, color: context.dash.textPrimary),
          ),
          const SizedBox(height: 2),
          Text(text, style: DashText.body(context)),
        ],
      ),
    );
    return DashCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DashCardHeader(icon: Icons.memory, title: 'What is happening?'),
          const SizedBox(height: 24),
          line('Now', e.now),
          line('Why', e.why),
          line('Next', e.next),
        ],
      ),
    );
  }
}

/// The Sync details' "Utreexo peers" value: how many are connected and how
/// many can serve what the node needs ([usefulUtreexoPeers]).
String utreexoPeersText({
  required int connected,
  required int useful,
  required bool needArchive,
}) => needArchive
    ? '$connected connected, $useful archive (it wants $minUtreexoPeers; '
          'blocks this old need archive peers)'
    : '$connected connected, $useful known to serve proofs (it wants '
          '$minUtreexoPeers)';

/// What this node checked itself versus accepted from the snapshot, peers
/// that serve proofs, and the chain facts the node reports.
class _DetailsCard extends ConsumerWidget {
  const _DetailsCard(this.status);
  final NodeStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final readiness = ref.watch(nodeReadinessProvider);
    final search = ref.watch(utreexoPeerSearchProvider);
    final b = ref.watch(verificationBreakdownProvider);
    final chain = status.chain;
    return DashCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DashCardHeader(
            icon: Icons.fact_check_outlined,
            title: 'Verification details',
            subtitle:
                'What this node checked itself, and what it accepted from '
                'the snapshot.',
          ),
          const SizedBox(height: 16),
          if (chain == null)
            const EmptyState(
              icon: Icons.sync_disabled,
              title: 'No chain data yet',
              message:
                  'Sync details appear here once the node API is '
                  'reachable.',
            )
          else ...[
            DashDetailRow('Block headers known', formatInt(chain.headerHeight)),
            // Peers' heights are from when they connected, so this
            // is an estimate and says so.
            if (readiness.peerTip case final tip?
                when tip > chain.validatedHeight)
              DashDetailRow(
                'Network tip (estimate from peers)',
                '${formatInt(tip)} · about '
                    '${formatInt(tip - chain.validatedHeight)} blocks left to verify',
              ),
            if (readiness.snapshotHeight > 0 || search.lastAttempt != null)
              DashDetailRow('Utreexo peers', () {
                final ready = (status.peers ?? const <Peer>[]).where(
                  (p) => p.isReady,
                );
                final needArchive = needsUtreexoArchive(
                  validatedHeight: chain.validatedHeight,
                  tip: readiness.peerTip,
                  snapshotHeight: readiness.snapshotHeight,
                );
                return utreexoPeersText(
                  connected: ready.where((p) => p.supportsUtreexo).length,
                  useful: usefulUtreexoPeers(
                    ready,
                    verified: search.added.toSet(),
                    needArchive: needArchive,
                  ).length,
                  needArchive: needArchive,
                );
              }()),
            if (search.restarts.isNotEmpty)
              DashDetailRow(
                'Automatic restarts',
                '${search.restarts.length}: Floresta had all headers but did '
                    'not start verifying (a known Floresta 0.9.1 stall)',
              ),
            if (status.disk case final disk?)
              DashDetailRow(
                'Data folder',
                [
                  if (disk.usedBytes case final u?) '${formatBytes(u)} used',
                  if (disk.freeBytes case final f?) '${formatBytes(f)} free',
                ].join(' · '),
              ),
            DashDetailRow(
              'Verified by this node',
              b == null
                  ? 'Block ${formatInt(chain.validatedHeight)} (network unknown)'
                  : b.verifiedByNode == 0
                  ? 'None yet'
                  : 'Blocks ${formatInt(b.acceptedUpTo + 1)} to '
                        '${formatInt(chain.validatedHeight)} '
                        '(${formatInt(b.verifiedByNode)})',
            ),
            if (b != null && b.snapshotApplied)
              DashDetailRow(
                'Accepted from snapshot',
                'Blocks 0 to ${formatInt(b.acceptedUpTo)}: the Utreexo state '
                    'built into Floresta, not yet re-checked here. Floresta '
                    're-checks it in the background; version 0.9.1 does not '
                    'report that progress.',
              )
            else if (b != null && b.snapshotHeight > 0 && b.verifiedByNode == 0)
              DashDetailRow(
                'Snapshot',
                'Will be used at block ${formatInt(b.snapshotHeight)} once '
                    'the headers reach it.',
              ),
            if (b != null && b.scriptsSkippedUpTo > 0)
              DashDetailRow(
                'Signature checks',
                'Skipped up to block ${formatInt(b.scriptsSkippedUpTo)} '
                    '(assume-valid, as in Bitcoin Core)',
              ),
            DashDetailRow(
              'Initial block download',
              chain.initialBlockDownload ? 'In progress' : 'Complete',
            ),
            DashDetailRow('Latest block time', _formatTime(chain.tipTime)),
            DashDetailRow('Best block hash', chain.bestBlockHash, mono: true),
            if (chain.utreexoLeaves case final leaves? when leaves > 0)
              DashDetailRow(
                'Utreexo accumulator',
                '${formatInt(leaves)} outputs in '
                    '${chain.utreexoRoots ?? '?'} roots',
              ),
            if (chain.sizeOnDisk case final size?)
              DashDetailRow('Chain state on disk', formatBytes(size)),
            if (chain.network == null)
              DashDetailRow('Reported chain', chain.chain),
            for (final w in chain.warnings) ...[
              const SizedBox(height: 8),
              Notice(tone: Tone.warning, title: 'Node warning', message: w),
            ],
          ],
        ],
      ),
    );
  }

  String _formatTime(DateTime t) {
    final l = t.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)} '
        '${two(l.hour)}:${two(l.minute)}';
  }
}
