import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync } from 'node:fs';
import { homedir, platform } from 'node:os';
import { join } from 'node:path';

const flutterVersion = '3.41.2';
const flutterCommand = platform() === 'win32' ? 'flutter.bat' : 'flutter';

function run(command, args, options = {}) {
  if (platform() === 'win32' && /\.(cmd|bat)$/i.test(command)) {
    execFileSync(
      'powershell.exe',
      [
        '-NoLogo',
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        `& '${command.replaceAll("'", "''")}' ${args.join(' ')}`,
      ],
      { stdio: 'inherit', ...options },
    );
    return;
  }

  execFileSync(command, args, { stdio: 'inherit', ...options });
}

function hasExpectedFlutterVersion(command, args = []) {
  try {
    const version = runWithOutput(command, [...args, '--version']);
    return version.includes(`Flutter ${flutterVersion}`);
  } catch {
    return false;
  }
}

function runWithOutput(command, args) {
  const options = {
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'ignore'],
  };

  if (platform() === 'win32' && /\.(cmd|bat)$/i.test(command)) {
    return execFileSync(
      'powershell.exe',
      [
        '-NoLogo',
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        `& '${command.replaceAll("'", "''")}' ${args.join(' ')}`,
      ],
      options,
    );
  }

  return execFileSync(command, args, options);
}

let flutterPath = process.env.FLUTTER_ROOT
  ? join(process.env.FLUTTER_ROOT, 'bin', flutterCommand)
  : flutterCommand;
const flutterArgs = [];

if (!hasExpectedFlutterVersion(flutterPath, flutterArgs)) {
  const flutterRoot = join(homedir(), '.cache', `flutter-${flutterVersion}`);
  flutterPath = join(flutterRoot, 'bin', flutterCommand);

  if (!existsSync(flutterPath)) {
    mkdirSync(join(homedir(), '.cache'), { recursive: true });
    run('git', [
      'clone',
      '--depth',
      '1',
      '--branch',
      flutterVersion,
      'https://github.com/flutter/flutter.git',
      flutterRoot,
    ]);
  }

  if (!existsSync(flutterPath)) {
    throw new Error(`Flutter ${flutterVersion} was not found at ${flutterPath}`);
  }
}

run(flutterPath, [...flutterArgs, 'config', '--enable-web']);
run(flutterPath, [...flutterArgs, 'pub', 'get']);
run(flutterPath, [...flutterArgs, 'build', 'web', '--release']);
