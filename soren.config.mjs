// Monkr QA: typecheck, the node tests, the production build, and a Hank browser smoke of the built app.
export default {
  name: 'Monkr',
  suites: {
    check: { type: 'cmd', cmd: 'npm', args: ['run', 'check'], description: 'svelte-check (types and Svelte diagnostics)', tags: ['regression'] },
    unit: { type: 'cmd', cmd: 'npm', args: ['test'], description: 'node --test over tools/test (bezels, device assets, transparent export)', tags: ['regression'] },
    build: { type: 'cmd', cmd: 'npm', args: ['run', 'build'], description: 'static build (adapter-static)', tags: ['regression'] },
    'hank-web': {
      tags: ['regression'], type: 'hank', flow: 'qa/app.flow.json', out: 'soren-artifacts/hank-web', lease: 'web',
      description: 'the built app opened in Chrome through Hank: it loads and shows the generator, screenshot kept',
      serve: { cmd: 'sh', args: ['-c', 'test -f build/index.html || npm run build; exec npx vite preview --host 127.0.0.1 --port {port} --strictPort'], url: 'http://127.0.0.1:{port}', readyTimeoutMs: 240000 },
    },
  },
  release: { requireGreen: ['check', 'unit', 'build', 'hank-web'] },
};
