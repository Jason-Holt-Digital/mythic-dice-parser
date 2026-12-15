import 'dart:io';

/// Fails when AGENTS.md no longer matches the repository.
///
/// - Every repository path AGENTS.md names, in backticks or as a relative
///   Markdown link, must exist.
/// - Every command in a fenced `bash ci` block must also be a `run:` command
///   in the Dart workflow, so CI keeps proving that the command works.
///
/// Run from the repository root: `dart run tool/check_agents_md.dart`.
void main() {
  final agents = File('AGENTS.md').readAsStringSync();
  final errors = <String>[];

  final pathLike = RegExp(r'^[\w./-]+$');
  // A name without a slash is a root file only when it starts with a letter,
  // so suffixes such as `_test.dart` are not read as paths.
  final fileName = RegExp(r'^[A-Za-z][\w.-]*\.(dart|md|ya?ml|json|toml)$');
  final references =
      {
        for (final m in RegExp('`([^`\n]+)`').allMatches(agents)) m[1]!,
        for (final m in RegExp(r'\]\(([^)#\s]+)\)').allMatches(agents)) m[1]!,
      }.where(
        (r) =>
            pathLike.hasMatch(r) && (r.contains('/') || fileName.hasMatch(r)),
      );
  for (final path in references) {
    if (FileSystemEntity.typeSync(path) == FileSystemEntityType.notFound) {
      errors.add('AGENTS.md names `$path`, which does not exist.');
    }
  }

  const workflowPath = '.github/workflows/dart.yml';
  final workflowCommands = File(workflowPath).readAsLinesSync().map((line) {
    var command = line.trim();
    if (command.startsWith('run:')) command = command.substring(4).trim();
    final quoted =
        command.length > 1 &&
        (command.startsWith('"') && command.endsWith('"') ||
            command.startsWith("'") && command.endsWith("'"));
    return quoted ? command.substring(1, command.length - 1) : command;
  }).toSet();

  final ciBlocks = RegExp(
    r'^```bash ci\n(.*?)^```',
    multiLine: true,
    dotAll: true,
  ).allMatches(agents);
  if (ciBlocks.isEmpty) {
    errors.add('AGENTS.md has no ```bash ci block of CI commands.');
  }
  for (final block in ciBlocks) {
    for (final command in block[1]!.split('\n').map((l) => l.trim())) {
      if (command.isEmpty || command.startsWith('#')) continue;
      if (!workflowCommands.contains(command)) {
        errors.add('`$command` is in AGENTS.md but not run by $workflowPath.');
      }
    }
  }

  if (errors.isEmpty) {
    stdout.writeln('AGENTS.md matches the repository.');
    return;
  }
  errors.forEach(stderr.writeln);
  exitCode = 1;
}
