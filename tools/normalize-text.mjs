// Normalizes the text files the foundation checker gates: LF endings, no trailing
// blanks, final newline. Flutter's generated template files ship CRLF on Windows.
import fs from 'node:fs';
import path from 'node:path';
import { repositoryFiles, root } from './validate-foundation.mjs';

const gated = (file) =>
  /\.(?:md|json|csv|mjs|ya?ml)$/.test(file) || ['.gitignore', '.gitattributes'].includes(path.basename(file));

const changed = [];
for (const file of repositoryFiles(root)) {
  if (!gated(file)) continue;
  const before = fs.readFileSync(file, 'utf8');
  const after = `${before.replace(/\r\n?/g, '\n').replace(/[\t ]+$/gm, '').replace(/\n+$/, '')}\n`;
  if (after !== before) {
    fs.writeFileSync(file, after);
    changed.push(path.relative(root, file).split(path.sep).join('/'));
  }
}
console.log(changed.length ? `Normalized ${changed.length} file(s):\n${changed.join('\n')}` : 'Nothing to normalize.');
