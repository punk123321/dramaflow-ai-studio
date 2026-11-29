import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/stage.dart';
import '../data/project.dart';
import '../state/project_store.dart';
import 'editor_panel.dart';
import 'stage_screen.dart';

/// Full-screen Concat-style Video & Transformative Editor screen.
class TransformativeEditorScreen extends StatelessWidget {
  const TransformativeEditorScreen({super.key, required this.project});

  final Project project;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0C0E),
      body: SafeArea(
        child: EditorPanel(
          project: project,
          pinned: true,
          onExport: () {
            context.read<ProjectStore>().open(project);
            Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => StageScreen(project: project, stage: Stage.render, title: 'Export Video'),
            ));
          },
        ),
      ),
    );
  }
}
