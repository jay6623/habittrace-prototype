const fs = require('node:fs');
const path = require('node:path');
const Module = require('node:module');
const assert = require('node:assert/strict');
const { test } = require('node:test');
const ts = require('typescript');
const React = require('react');
for (const ext of ['.ts', '.tsx']) require.extensions[ext] = (module, filename) => module._compile(ts.transpileModule(fs.readFileSync(filename, 'utf8'), { compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX } }).outputText, filename);
const calls = { preview: [], create: [], reads: 0 };
const preview = { candidates: [{ start: '2099-01-05T10:00:00Z', end: '2099-01-05T10:30:00Z', rank: 1, success_probability: .7, personalized: false, history_samples: 0 }], warnings: [] };
let nextPreview = async () => preview;
const originalLoad = Module._load;
Module._load = function(request, ...args) {
  if (request === '@/lib/api') return {
    previewNewPlanTimes: async (input) => { calls.preview.push(input); return nextPreview(input); },
    getTasks: async () => { calls.reads++; return []; },
    createTask: async (input) => { calls.create.push(input); return { id: 'created' }; },
  };
  if (request === '@/components/ui/toast') return { useToast: () => ({ success() {} }) };
  if (request === '@/lib/refresh') return { notifyDataChanged() {} };
  return originalLoad.call(this, request.startsWith('@/') ? path.join(__dirname, '..', request.slice(2)) : request, ...args);
};
const Finder = require('../components/new-plan-time-finder.tsx').default;

function harness() {
  const hooks = [], effects = [];
  let index = 0;
  const previous = Object.fromEntries(['useState', 'useRef', 'useEffect'].map(name => [name, React[name]]));
  React.useState = value => {
    const i = index++;
    if (!hooks[i]) hooks[i] = { value: typeof value === 'function' ? value() : value };
    return [hooks[i].value, next => { hooks[i].value = typeof next === 'function' ? next(hooks[i].value) : next; }];
  };
  React.useRef = value => {
    const i = index++;
    if (!hooks[i]) hooks[i] = { current: value };
    return hooks[i];
  };
  React.useEffect = (effect, dependencies) => {
    const i = index++;
    if (!hooks[i] || dependencies.some((v, j) => !Object.is(v, hooks[i].dependencies[j]))) {
      hooks[i]?.cleanup?.();
      hooks[i] = { dependencies };
      effects.push(() => { hooks[i].cleanup = effect(); });
    }
  };
  const props = { date: '2099-01-05', preferences: { defaultDuration: 30, workStart: '09:00', workEnd: '12:00' }, onCreated() {}, onSavingChange() {} };
  return {
    props,
    render() { index = 0; const tree = Finder(props); while (effects.length) effects.shift()(); return tree; },
    close() { for (const hook of hooks) hook?.cleanup?.(); Object.assign(React, previous); },
  };
}
function nodes(node) {
  if (Array.isArray(node)) return node.flatMap(nodes);
  if (!node || typeof node !== 'object') return [];
  return [node, ...nodes(node.props?.children)];
}
const settle = () => new Promise(resolve => setImmediate(resolve));
function title(tree, value) { nodes(tree).find(n => n.type === 'input' && n.props.placeholder).props.onChange({ target: { value } }); }
function submit(tree) { nodes(tree).find(n => n.type === 'form').props.onSubmit({ preventDefault() {} }); }
function reset() { calls.preview = []; calls.create = []; calls.reads = 0; nextPreview = async () => preview; }

test('new-plan search works without tasks and saves only after explicit selection and add', async () => {
  reset(); const app = harness();
  try {
    title(app.render(), 'Read a chapter');
    submit(app.render()); await settle();
    let tree = app.render();
    assert.equal(calls.preview.length, 1);
    assert.equal(calls.reads, 0);
    assert.equal(calls.create.length, 0);
    nodes(tree).find(n => n.type === 'button' && n.props['aria-pressed'] === false).props.onClick();
    assert.equal(calls.create.length, 0);
    tree = app.render();
    await nodes(tree).find(n => n.type === 'button' && n.props.children === 'Add plan at selected time').props.onClick();
    await settle();
    assert.equal(calls.preview.length, 2, 'availability is refreshed before save');
    assert.equal(calls.create.length, 1);
    assert.equal(calls.create[0].title, 'Read a chapter');
    assert.equal(calls.create[0].planned_date, '2099-01-05');
  } finally { app.close(); }
});

test('input and date changes discard late preview responses', async () => {
  reset(); let resolve; nextPreview = () => new Promise(r => { resolve = r; });
  const app = harness();
  try {
    title(app.render(), 'Old title'); submit(app.render());
    title(app.render(), 'New title'); app.props.date = '2099-01-06'; app.render();
    resolve(preview); await settle();
    assert.ok(!nodes(app.render()).some(n => n.type === 'button' && n.props['aria-pressed'] !== undefined));
    assert.equal(calls.create.length, 0);
  } finally { app.close(); }
});

test('a candidate removed during availability recheck is never saved', async () => {
  reset(); const app = harness();
  try {
    title(app.render(), 'Read a chapter'); submit(app.render()); await settle();
    nodes(app.render()).find(n => n.type === 'button' && n.props['aria-pressed'] === false).props.onClick();
    nextPreview = async () => ({ candidates: [], warnings: [] });
    nodes(app.render()).find(n => n.type === 'button' && n.props.children === 'Add plan at selected time').props.onClick();
    await settle();
    assert.equal(calls.create.length, 0);
    assert.ok(nodes(app.render()).some(n => n.props?.role === 'alert'));
  } finally { app.close(); }
});
