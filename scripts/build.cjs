const {mkdirSync, readdirSync, copyFileSync, readFileSync, writeFileSync} = require('node:fs');
const {createHash} = require('node:crypto');
const {resolve, join} = require('node:path');

const project = resolve(__dirname, '..');
const output = resolve(process.argv[2] ?? join(project, 'www'));
function copyMatching(source, destination, matches) {
  mkdirSync(destination, {recursive:true});
  for (const name of readdirSync(source)) {
    if (matches.test(name)) copyFileSync(join(source,name),join(destination,name));
  }
}

copyMatching(join(project,'phaser-game'), output, /^(index\.html|game\.css|game\.mjs|estate\.mjs|lantern-trail\.jpg|(?:village|festival)(?:-view)?\.mjs|festival-[a-z]+(?:-\d)?\.(?:jpg|png))$/);
copyMatching(join(project,'native','art'), join(output,'art'), /\.(png|jpg)$/);
copyMatching(join(project,'native','audio'), join(output,'audio'), /\.wav$/);
copyFileSync(require.resolve('phaser/dist/phaser.min.js'), join(output,'phaser.min.js'));
copyFileSync(join(project,'node_modules','phaser','LICENSE.md'), join(output,'PHASER-LICENSE.md'));

const page = join(output,'index.html');
const html = readFileSync(page,'utf8').replace(/"(game\.css|game\.mjs)"/g,(_,file) => {
  const revision = createHash('sha256').update(readFileSync(join(output,file))).digest('hex').slice(0,12);
  return '"' + file + '?v=' + revision + '"';
});
writeFileSync(page,html);
