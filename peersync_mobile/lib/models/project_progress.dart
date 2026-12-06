import 'group.dart';
import 'milestone.dart';
import 'project.dart';
import 'task.dart';

class ProjectProgress {
  /// Calculates completion for one milestone.
  ///
  /// Completed milestone = 100%.
  /// Otherwise, use its completed tasks when tasks are available.
  /// If it has no tasks, use its own status.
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

    if (milestoneTasks.isEmpty) {
      return 0.0;
    }

    final completed = milestoneTasks.where(
      (task) => task.status.toLowerCase().trim() == 'completed',
    ).length;

    return completed / milestoneTasks.length;
  }

  /// Calculates progress for a project using its milestones first.
  /// Falls back to task completion if the project has no milestones.
  static double projectRate({
    required Project project,
    required List<Milestone> milestones,
    required List<Task> tasks,
  }) {
    final projectMilestones = milestones
        .where((milestone) => milestone.projectID == project.id)
        .toList();

    if (projectMilestones.isNotEmpty) {
      final total = projectMilestones.fold<double>(
        0,
        (sum, milestone) => sum + milestoneRate(milestone, tasks),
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
  /// Only milestones assigned to this group and its tasks are considered.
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

    final groupTasks = tasks.where(
      (task) => task.groupID == group.id,
    ).toList();

    if (groupMilestones.isNotEmpty) {
      final total = groupMilestones.fold<double>(
        0,
        (sum, milestone) {
          final milestoneTasks = groupTasks
              .where((task) => task.milestoneID == milestone.id)
              .toList();

          if (milestone.status.toLowerCase().trim() == 'completed') {
            return sum + 1.0;
          }

          if (milestoneTasks.isEmpty) {
            return sum;
          }

          final completed = milestoneTasks.where(
            (task) => task.status.toLowerCase().trim() == 'completed',
          ).length;

          return sum + completed / milestoneTasks.length;
        },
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