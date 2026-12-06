import 'group.dart';
import 'milestone.dart';
import 'project.dart';
import 'task.dart';

class ProjectProgress {
  /// Calculates completion for one milestone.
  ///
  /// A completed milestone is 100%.
  /// Otherwise, completion is based on its completed tasks.
  static double milestoneRate(
    Milestone milestone,
    List<Task> tasks,
  ) {
    if (milestone.status.toLowerCase().trim() == 'completed') {
      return 1.0;
    }

    final milestoneTasks = tasks
        .where((task) => task.milestoneID == milestone.id)
        .toList();

    if (milestoneTasks.isEmpty) return 0.0;

    final completed = milestoneTasks.where(
      (task) => task.status.toLowerCase().trim() == 'completed',
    ).length;

    return completed / milestoneTasks.length;
  }

  /// Calculates project completion by averaging the progress of its groups.
  ///
  /// Each group has equal weight in the project completion rate.
  /// Shared milestones are included in each group's progress.
  /// If the project has no groups, falls back to milestone/task completion.
  static double projectRate({
    required Project project,
    required List<Group> groups,
    required List<Milestone> milestones,
    required List<Task> tasks,
  }) {
    final projectGroups = groups
        .where((group) => group.projectID == project.id)
        .toList();

    if (projectGroups.isNotEmpty) {
      final total = projectGroups.fold<double>(
        0.0,
        (sum, group) =>
            sum +
            groupRate(
              group: group,
              milestones: milestones,
              tasks: tasks,
            ),
      );

      return total / projectGroups.length;
    }

    // Fallback for projects that do not have groups yet.
    final projectMilestones = milestones
        .where((milestone) => milestone.projectID == project.id)
        .toList();

    if (projectMilestones.isNotEmpty) {
      final total = projectMilestones.fold<double>(
        0.0,
        (sum, milestone) =>
            sum + milestoneRate(milestone, tasks),
      );

      return total / projectMilestones.length;
    }

    final projectTasks = tasks
        .where((task) => task.projectID == project.id)
        .toList();

    if (projectTasks.isEmpty) return 0.0;

    final completed = projectTasks.where(
      (task) => task.status.toLowerCase().trim() == 'completed',
    ).length;

    return completed / projectTasks.length;
  }

  /// Calculates progress for one group within a project.
  ///
  /// Includes milestones assigned to this group and shared milestones.
  static double groupRate({
    required Group group,
    required List<Milestone> milestones,
    required List<Task> tasks,
  }) {
    final groupMilestones = milestones.where((milestone) {
      return milestone.projectID == group.projectID &&
          (milestone.groupID.isEmpty ||
              milestone.groupID.contains(group.id));
    }).toList();

    final groupTasks = tasks.where((task) {
      return task.projectID == group.projectID &&
          task.groupID == group.id;
    }).toList();

    if (groupMilestones.isNotEmpty) {
      final total = groupMilestones.fold<double>(
        0.0,
        (sum, milestone) =>
            sum + milestoneRate(milestone, groupTasks),
      );

      return total / groupMilestones.length;
    }

    if (groupTasks.isEmpty) return 0.0;

    final completed = groupTasks.where(
      (task) => task.status.toLowerCase().trim() == 'completed',
    ).length;

    return completed / groupTasks.length;
  }
}
