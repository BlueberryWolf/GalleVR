// ignore_for_file: avoid_print

import 'dart:io';
import 'package:path/path.dart' as p;

void main(List<String> args) async {
  try {
    await _buildAppAndScript();
    final issFile = _locateScript();
    await _patchScript(issFile);
    final compiler = _locateCompiler();
    await _compileInstaller(compiler, issFile);
    print('Installer successfully generated!');
  } catch (e) {
    stderr.writeln('Error: $e');
    exit(1);
  }
}

Future<void> _buildAppAndScript() async {
  print('Building app and generating Inno Setup script...');
  final env = Map<String, String>.from(Platform.environment);
  env.putIfAbsent(
    'CMAKE_BUILD_PARALLEL_LEVEL',
    () => Platform.numberOfProcessors.toString(),
  );
  final process = await Process.start(
    'dart',
    ['run', 'inno_bundle:build', '--release', '--no-installer'],
    environment: env,
    runInShell: true,
    mode: ProcessStartMode.inheritStdio,
  );
  final exitCode = await process.exitCode;
  if (exitCode != 0) {
    throw ProcessException('dart', ['run', 'inno_bundle:build'], 'Build failed', exitCode);
  }
}

File _locateScript() {
  final path = p.join(
    Directory.current.path,
    'build',
    'windows',
    'x64',
    'installer',
    'release',
    'inno-script.iss',
  );
  final file = File(path);
  if (!file.existsSync()) {
    throw FileSystemException('Generated ISS script not found', path);
  }
  return file;
}

Future<void> _patchScript(File file) async {
  print('Patching Inno Setup script to handle process termination and migration...');
  var content = await file.readAsString();

  if (content.contains('AppId=2fc54373-926e-545c-883a-dabcd36b229f')) {
    content = content.replaceFirst(
      'AppId=2fc54373-926e-545c-883a-dabcd36b229f',
      'AppId=2fc54373-926e-545c-883a-dabcd36b229f\nCloseApplications=no',
    );
  }

  final migratorPath = p.join(
    Directory.current.path,
    'build',
    'windows',
    'x64',
    'runner',
    'Release',
    'GalleVR-Migrator.exe',
  );
  final escapedMigratorPath = migratorPath.replaceAll('/', '\\');

  if (content.contains('[Files]')) {
    content = content.replaceFirst(
      '[Files]',
      '[Files]\nSource: "$escapedMigratorPath"; DestDir: "{tmp}"; Flags: dontcopy',
    );
  } else {
    throw Exception('Could not find [Files] section in generated ISS file.');
  }

  final customPascalCode = r'''
function InitializeSetup(): Boolean;
var
  ResultCode: Integer;
begin
  Result := True;
  
  if DirExists(ExpandConstant('{commonpf}\GalleVR')) then
  begin
    ExtractTemporaryFile('GalleVR-Migrator.exe');
    ShellExec('runas', ExpandConstant('{tmp}\GalleVR-Migrator.exe'), ExpandConstant('"{commonpf}\GalleVR"'), '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  end;
end;

procedure StopRunningGalleVR();
var
  ResultCode: Integer;
begin
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/IM gallevr_daemon.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Sleep(500);
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /IM GalleVR.exe /IM gallevr_daemon.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  StopRunningGalleVR();
end;

function InitializeUninstall(): Boolean;
begin
  Result := True;
  StopRunningGalleVR();
end;
''';

  if (content.contains('[Code]')) {
    content = content.replaceFirst('[Code]', '[Code]\n$customPascalCode');
  } else {
    content = '$content\n[Code]\n$customPascalCode';
  }

  await file.writeAsString(content);
}

File _locateCompiler() {
  final sysPath = 'C:\\Program Files (x86)\\Inno Setup 6\\ISCC.exe';
  final userProfile = Platform.environment['UserProfile'] ?? '';
  final userPath = p.join(userProfile, 'AppData', 'Local', 'Programs', 'Inno Setup 6', 'ISCC.exe');

  if (File(sysPath).existsSync()) {
    return File(sysPath);
  }
  if (userProfile.isNotEmpty && File(userPath).existsSync()) {
    return File(userPath);
  }
  throw FileSystemException('Inno Setup Compiler (ISCC.exe) not found. Please install Inno Setup 6.');
}

Future<void> _compileInstaller(File compiler, File issFile) async {
  print('Compiling installer...');
  final process = await Process.start(
    compiler.path,
    [issFile.path],
    runInShell: true,
    mode: ProcessStartMode.inheritStdio,
  );
  final exitCode = await process.exitCode;
  if (exitCode != 0) {
    throw ProcessException(compiler.path, [issFile.path], 'Compilation failed', exitCode);
  }
}
