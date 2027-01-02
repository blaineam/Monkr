// Monkr QA: typecheck, the node tests, the production build, and a Hank browser smoke of the built app.
export default {
  name: 'Monkr',
  // GitHub's Macs run the same suites (.github/pipeline.json); `soren pull` brings the results to the QA page.
  github: { repo: 'blaineam/Monkr', workflow: 'pipeline.yml' },
  suites: {
    check: { type: 'cmd', cmd: 'npm', args: ['run', 'check'], description: 'svelte-check (types and Svelte diagnostics)', tags: ['regression'] },
    unit: { type: 'cmd', cmd: 'npm', args: ['test'], description: 'node --test over tools/test (bezels, device assets, transparent export)', tags: ['regression'] },
    build: { type: 'cmd', cmd: 'npm', args: ['run', 'build'], description: 'static build (adapter-static)', tags: ['regression'] },
    'apple-kit': { type: 'cmd', cmd: 'swift', args: ['test', '--package-path', 'apple'], description: 'MonkrKit: devices, documents and export', tags: ['apple'] },
    'apple-mac': {
      type: 'xcodebuild-test', platform: 'macos', project: 'apple/Monkr.xcodeproj', scheme: 'Monkr', xcodegen: true, destination: 'platform=macOS',
      extraArgs: ['-only-testing:MonkrAppTests', '-parallel-testing-enabled', 'NO', 'CODE_SIGNING_ALLOWED=YES', 'CODE_SIGN_IDENTITY=-', 'CODE_SIGN_ENTITLEMENTS='],
      vm: true, description: 'the Mac app: editing devices, defaults, drawing', tags: ['apple'],
    },
    'apple-ios': {
      buildGroup: 'apple-ios',
      type: 'xcodebuild-test', platform: 'ios', project: 'apple/Monkr.xcodeproj', scheme: 'Monkr', xcodegen: true,
      destination: 'platform=iOS Simulator,name=iPhone 17 Pro', signing: { team: '8ZVSPZYSVF' }, extraArgs: ['-only-testing:MonkrAppTests', '-parallel-testing-enabled', 'NO'],
      description: 'the iPhone app: editing devices, defaults, drawing', tags: ['apple'],
    },
    'apple-ui-ipad': {
      buildGroup: 'apple-ios',
      type: 'xcodebuild-test', platform: 'ios', project: 'apple/Monkr.xcodeproj', scheme: 'Monkr', xcodegen: true,
      destination: 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)', signing: { team: '8ZVSPZYSVF' }, extraArgs: ['-only-testing:MonkrUITests', '-parallel-testing-enabled', 'NO'],
      description: 'the editor on an iPad: device controls, with a pointer', tags: ['apple', 'ui'],
    },
    'hank-web': {
      tags: ['regression'], type: 'hank', flow: 'qa/app.flow.json', out: 'soren-artifacts/hank-web', lease: 'web',
      description: 'the built app opened in Chrome through Hank: it loads and shows the generator, screenshot kept',
      serve: { cmd: 'sh', args: ['-c', 'test -f build/index.html || npm run build; exec npx vite preview --host 127.0.0.1 --port {port} --strictPort'], url: 'http://127.0.0.1:{port}', readyTimeoutMs: 240000 },
    },
  },
  release: { requireGreen: ['check', 'unit', 'build', 'hank-web'] },
};
