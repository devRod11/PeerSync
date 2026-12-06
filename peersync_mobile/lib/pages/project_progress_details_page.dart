
import 'package:flutter/material.dart';

import '../models/group.dart';
import '../models/milestone.dart';
import '../models/project.dart';
import '../models/project_progress.dart';
import '../models/task.dart';
import '../widgets/shared_widgets.dart';

class ProjectProgressDetailsPage extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final projectProgress = ProjectProgress.projectRate(
      project: project,
      milestones: milestones,
      tasks: tasks,
    );

    final projectMilestones = milestones
        .where((milestone) => milestone.projectID == project.id)
        .toList()
      ..sort((a, b) => a.sequence.compareTo(b.sequence));

    final projectTasks = tasks
        .where((task) => task.projectID == project.id)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Project overview'),
      ),
      body: PageBody(
        children: [
          ScreenHeading(
            eyebrow: project.academicYear.toUpperCase(),
            title: project.title,
            detail: project.description.isEmpty
                ? 'Project progress and group summary.'
                : project.description,
          ),
          InfoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('PROJECT COMPLETION RATE', style: tinyCaps),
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
                  '${groups.length} groups',
                  style: subStyle,
                ),
              ],
            ),
          ),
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
            professorView ? 'Project groups' : 'My group progress',
          ),
          if (groups.isEmpty)
            const InfoCard(
              child: Text(
                'No groups are assigned to this project yet.',
                style: subStyle,
              ),
            )
          else
            ...groups.map((group) {
              final groupTasks = tasks
                  .where((task) => task.groupID == group.id)
                  .toList();

              final groupMilestones = milestones.where((milestone) {
                return milestone.projectID == project.id &&
                    (milestone.groupID.isEmpty ||
                        milestone.groupID.contains(group.id));
              }).toList();

              final rate = ProjectProgress.groupRate(
                group: group,
                milestones: milestones,
                tasks: tasks,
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
                          child: Text(group.groupName, style: titleStyle),
                        ),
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
                      '$completedMilestones of ${groupMilestones.length} '
                      'milestones completed',
                      style: subStyle,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$completedTasks of ${groupTasks.length} '
                      'tasks completed',
                      style: subStyle,
                    ),
                    if (professorView && group.members.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        '${group.members.length} group members',
                        style: subStyle,
                      ),
                    ],
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}