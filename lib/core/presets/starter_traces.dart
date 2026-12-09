import 'package:flutter/material.dart';
import '../models/trace_gesture.dart';

/// Out-of-the-box Traces so users can draw and launch immediately on first open.
List<TraceItem> buildStarterTraces() {
  final now = DateTime.now();

  return [
    // 1. Lightning bolt -> Toggle Flashlight
    TraceItem(
      id: 'starter_torch',
      name: 'Flashlight',
      colorValue: 0xFFB86E08,
      iconCodePoint: Icons.flashlight_on_rounded.codePoint,
      isPinned: true,
      createdAt: now,
      action: const TraceAction(
        type: TraceActionType.systemAction,
        target: 'flashlight',
        label: 'Toggle Flashlight',
        systemAction: SystemActionKind.flashlight,
      ),
      samples: [
        [
          TraceStroke(
            points: const [
              Point2D(x: 0.65, y: 0.10),
              Point2D(x: 0.35, y: 0.50),
              Point2D(x: 0.65, y: 0.50),
              Point2D(x: 0.35, y: 0.90),
            ],
          ),
        ],
      ],
    ),

    // 2. Circle ("O") -> Web Search / Browser
    TraceItem(
      id: 'starter_browser',
      name: 'Quick Web',
      colorValue: 0xFF2554C7,
      iconCodePoint: Icons.public_rounded.codePoint,
      isPinned: true,
      createdAt: now,
      action: const TraceAction(
        type: TraceActionType.url,
        target: 'https://www.google.com',
        label: 'Google Search',
      ),
      samples: [
        [
          TraceStroke(
            points: const [
              Point2D(x: 0.50, y: 0.15),
              Point2D(x: 0.80, y: 0.30),
              Point2D(x: 0.85, y: 0.55),
              Point2D(x: 0.70, y: 0.82),
              Point2D(x: 0.45, y: 0.85),
              Point2D(x: 0.20, y: 0.70),
              Point2D(x: 0.15, y: 0.42),
              Point2D(x: 0.32, y: 0.20),
              Point2D(x: 0.50, y: 0.15),
            ],
          ),
        ],
      ],
    ),

    // 3. "C" shape -> Open Camera
    TraceItem(
      id: 'starter_camera',
      name: 'Camera',
      colorValue: 0xFFC93B3B,
      iconCodePoint: Icons.camera_alt_rounded.codePoint,
      isPinned: true,
      createdAt: now,
      action: const TraceAction(
        type: TraceActionType.systemAction,
        target: 'camera',
        label: 'Open Camera',
        systemAction: SystemActionKind.camera,
      ),
      samples: [
        [
          TraceStroke(
            points: const [
              Point2D(x: 0.78, y: 0.24),
              Point2D(x: 0.55, y: 0.14),
              Point2D(x: 0.30, y: 0.24),
              Point2D(x: 0.20, y: 0.50),
              Point2D(x: 0.30, y: 0.76),
              Point2D(x: 0.55, y: 0.86),
              Point2D(x: 0.78, y: 0.76),
            ],
          ),
        ],
      ],
    ),

    // 4. "V" checkmark -> Clipboard Search
    TraceItem(
      id: 'starter_clip_search',
      name: 'Search Clipboard',
      colorValue: 0xFF0E7490,
      iconCodePoint: Icons.content_paste_search_rounded.codePoint,
      createdAt: now,
      action: const TraceAction(
        type: TraceActionType.clipboardSearch,
        target: 'https://www.google.com/search?q=',
        label: 'Search Clipboard on Web',
      ),
      samples: [
        [
          TraceStroke(
            points: const [
              Point2D(x: 0.20, y: 0.22),
              Point2D(x: 0.50, y: 0.82),
              Point2D(x: 0.82, y: 0.22),
            ],
          ),
        ],
      ],
    ),

    // 5. "M" -> Media Play/Pause
    TraceItem(
      id: 'starter_media',
      name: 'Play / Pause',
      colorValue: 0xFF6B4EC2,
      iconCodePoint: Icons.play_circle_fill_rounded.codePoint,
      createdAt: now,
      action: const TraceAction(
        type: TraceActionType.systemAction,
        target: 'media_play_pause',
        label: 'Media Play / Pause',
        systemAction: SystemActionKind.mediaPlayPause,
      ),
      samples: [
        [
          TraceStroke(
            points: const [
              Point2D(x: 0.18, y: 0.82),
              Point2D(x: 0.28, y: 0.20),
              Point2D(x: 0.50, y: 0.56),
              Point2D(x: 0.72, y: 0.20),
              Point2D(x: 0.82, y: 0.82),
            ],
          ),
        ],
      ],
    ),

    // 6. Multi-stroke "+" -> Focus Flow (Multi-step Flow Trace)
    TraceItem(
      id: 'starter_flow_focus',
      name: 'Focus Flow',
      colorValue: 0xFF1F7A54,
      iconCodePoint: Icons.bolt_rounded.codePoint,
      isPinned: true,
      createdAt: now,
      action: const TraceAction(
        type: TraceActionType.flow,
        target: 'flow',
        label: 'Mute + Timer',
      ),
      flowSteps: const [
        FlowStep(
          id: 'step_1',
          delayMs: 0,
          action: TraceAction(
            type: TraceActionType.systemAction,
            target: 'muteMedia',
            label: 'Mute Volume',
            systemAction: SystemActionKind.muteMedia,
          ),
        ),
        FlowStep(
          id: 'step_2',
          delayMs: 350,
          action: TraceAction(
            type: TraceActionType.systemAction,
            target: 'timer',
            label: 'Open Timer',
            systemAction: SystemActionKind.timer,
          ),
        ),
      ],
      samples: [
        [
          TraceStroke(
            points: const [
              Point2D(x: 0.50, y: 0.18),
              Point2D(x: 0.50, y: 0.82),
            ],
          ),
          TraceStroke(
            points: const [
              Point2D(x: 0.18, y: 0.50),
              Point2D(x: 0.82, y: 0.50),
            ],
          ),
        ],
      ],
    ),
  ];
}
