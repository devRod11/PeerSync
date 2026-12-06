
import 'package:flutter/material.dart';

import '../models/group.dart';
import '../models/milestone.dart';
import '../models/project.dart';
import '../models/project_progress.dart';
import '../models/task.dart';
import '../widgets/shared_widgets.dart';

class ProjectProgressDetailsPage extends StatefulWidget {
  final Project project;
  final List<Group> groups;
  final List<Milestone> milestones;
  final List<Task> tasks;
  final bool professorView;

  const ProjectProgressDetailsPage({
    super.key,
    required this.project,
    required this.groups,
    required this.milestones,
    required this.tasks,
    this.professorView = true,
  });

  @override
  State<ProjectProgressDetailsPage> createState() =>
      _ProjectProgressDetailsPageState();
}

class _ProjectProgressDetailsPageState
    extends State<ProjectProgressDetailsPage> {
  String? _selectedGroupID;

  void _selectGroup(Group group) {
    setState(() {
      _selectedGroupID = group.id;
    });
  }

  @override
  Widget build(BuildContext context) {
    final projectProgress = ProjectProgress.projectRate(
      project: widget.project,
      groups: widget.groups,
      milestones: widget.milestones,
      tasks: widget.tasks,
    );

    final projectMilestones = widget.milestones
        .where((milestone) => milestone.projectID == widget.project.id)
        .toList()
      ..sort((a, b) => a.sequence.compareTo(b.sequence));

    final projectTasks = widget.tasks
        .where((task) => task.projectID == widget.project.id)
        .toList();

    final selectedGroup = widget.groups.cast<Group?>().firstWhere(
          (group) => group?.id == _selectedGroupID,
          orElse: () => null,
        );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Project overview'),
      ),
      body: PageBody(
        children: [
          ScreenHeading(
            eyebrow: widget.project.academicYear.toUpperCase(),
            title: widget.project.title,
            detail: widget.project.description.isEmpty
                ? 'Project progress and group summary.'
                : widget.project.description,
          ),

          // Overall project progress.
          InfoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'PROJECT COMPLETION RATE',
                  style: tinyCaps,
                ),
                const SizedBox(height: 8),
                Text(
                  '${(projectProgress * 100).round()}%',
                  style: titleStyle.copyWith(fontSize: 28),
                ),
                const SizedBox(height: 8),
                ProgressBar(value: projectProgress),
                const SizedBox(height: 8),
                Text(
                  '${projectMilestones.length} milestones · '
                  '${projectTasks.length} tasks · '
                  '${widget.groups.length} groups',
                  style: subStyle,
                ),
              ],
            ),
          ),

          // Selected group's progression appears here.
          if (selectedGroup != null) ...[
            const SectionHeading('Selected group progression'),
            _buildSelectedGroupProgress(
              selectedGroup,
              projectMilestones,
            ),
          ],

          const SectionHeading('Milestone overview'),

          if (projectMilestones.isEmpty)
            const InfoCard(
              child: Text(
                'No milestones have been created for this project.',
                style: subStyle,
              ),
            )
          else
            ...projectMilestones.map((milestone) {
              final rate = ProjectProgress.milestoneRate(
                milestone,
                projectTasks,
              );

              final milestoneTasks = projectTasks
                  .where((task) => task.milestoneID == milestone.id)
                  .length;

              return InfoCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(milestone.title, style: titleStyle),
                    const SizedBox(height: 5),
                    Text(
                      '$milestoneTasks tasks · ${milestone.status}',
                      style: subStyle,
                    ),
                    const SizedBox(height: 9),
                    ProgressBar(value: rate),
                    const SizedBox(height: 5),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${(rate * 100).round()}%',
                        style: subStyle,
                      ),
                    ),
                  ],
                ),
              );
            }),

          SectionHeading(
            widget.professorView
                ? 'Project groups'
                : 'My group progress',
          ),

          if (widget.groups.isEmpty)
            const InfoCard(
              child: Text(
                'No groups are assigned to this project yet.',
                style: subStyle,
              ),
            )
          else
            ...widget.groups.map((group) {
              final groupTasks = widget.tasks
                  .where((task) => task.groupID == group.id)
                  .toList();

              final groupMilestones = widget.milestones.where((milestone) {
                return milestone.projectID == widget.project.id &&
                    (milestone.groupID.isEmpty ||
                        milestone.groupID.contains(group.id));
              }).toList();

              final rate = ProjectProgress.groupRate(
                group: group,
                milestones: widget.milestones,
                tasks: widget.tasks,
              );

              final completedTasks = groupTasks.where(
                (task) =>
                    task.status.toLowerCase().trim() == 'completed',
              ).length;

              final completedMilestones = groupMilestones.where(
                (milestone) =>
                    milestone.status.toLowerCase().trim() == 'completed',
              ).length;

              final isSelected = _selectedGroupID == group.id;

              return Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  border: Border.all(
                    color: isSelected
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outlineVariant,
                    width: isSelected ? 2 : 1,
                  ),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _selectGroup(group),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Semantics(
                        button: true,
                        selected: isSelected,
                        label: '${group.groupName}, '
                            '${(rate * 100).round()}% complete',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    group.groupName,
                                    style: titleStyle,
                                  ),
                                ),
                                if (isSelected)
                                  Icon(
                                    Icons.check_circle,
                                    color: Theme.of(context)
                                        .colorScheme.primary,
                                    size: 18,
                                  )
                                else
                                  const Icon(
                                    Icons.chevron_right,
                                    size: 20,
                                  ),
                                const SizedBox(width: 6),
                                Text(
                                  '${(rate * 100).round()}%',
                                  style: titleStyle,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ProgressBar(value: rate),
                            const SizedBox(height: 10),
                            Text(
                              '$completedMilestones of '
                              '${groupMilestones.length} milestones completed',
                              style: subStyle,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$completedTasks of ${groupTasks.length} '
                              'tasks completed',
                              style: subStyle,
                            ),
                            if (widget.professorView &&
                                group.members.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                '${group.members.length} group members',
                                style: subStyle,
                              ),
                            ],
                            const SizedBox(height: 5),
                            Text(
                              isSelected
                                  ? 'Currently viewing this group'
                                  : 'Tap to view group progression',
                              style: subStyle.copyWith(
                                color: Theme.of(context)
                                    .colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildSelectedGroupProgress(
    Group group,
    List<Milestone> projectMilestones,
  ) {
    final groupTasks = widget.tasks
        .where((task) => task.groupID == group.id)
        .toList();

    final groupMilestones = projectMilestones.where((milestone) {
      return milestone.groupID.isEmpty ||
          milestone.groupID.contains(group.id);
    }).toList()
      ..sort((a, b) => a.sequence.compareTo(b.sequence));

    final progress = ProjectProgress.groupRate(
      group: group,
      milestones: widget.milestones,
      tasks: widget.tasks,
    );

    final completedTasks = groupTasks.where(
      (task) => task.status.toLowerCase().trim() == 'completed',
    ).length;

    final completedMilestones = groupMilestones.where(
      (milestone) =>
          milestone.status.toLowerCase().trim() == 'completed',
    ).length;

    return InfoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  group.groupName,
                  style: titleStyle.copyWith(fontSize: 18),
                ),
              ),
              const BadgeX('Selected', dark: true),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'OVERALL GROUP COMPLETION',
            style: tinyCaps,
          ),
          const SizedBox(height: 6),
          Text(
            '${(progress * 100).round()}%',
            style: titleStyle.copyWith(fontSize: 28),
          ),
          const SizedBox(height: 8),
          ProgressBar(value: progress),
          const SizedBox(height: 12),
          Text(
            '$completedMilestones of ${groupMilestones.length} '
            'milestones completed',
            style: subStyle,
          ),
          const SizedBox(height: 4),
          Text(
            '$completedTasks of ${groupTasks.length} tasks completed',
            style: subStyle,
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),
          const Text(
            'CHAPTER / MILESTONE PROGRESSION',
            style: tinyCaps,
          ),
          const SizedBox(height: 10),
          if (groupMilestones.isEmpty)
            const Text(
              'No milestones are assigned to this group.',
              style: subStyle,
            )
          else
            ...groupMilestones.map((milestone) {
              final milestoneTasks = groupTasks
                  .where((task) => task.milestoneID == milestone.id)
                  .toList();

              final rate = ProjectProgress.milestoneRate(
                milestone,
                milestoneTasks,
              );

              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            milestone.title,
                            style: titleStyle,
                          ),
                        ),
                        Text(
                          '${(rate * 100).round()}%',
                          style: subStyle.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${milestoneTasks.length} tasks · '
                      '${milestone.status}',
                      style: subStyle,
                    ),
                    const SizedBox(height: 7),
                    ProgressBar(value: rate),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
