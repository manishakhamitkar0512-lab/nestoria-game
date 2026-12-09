const {mkdirSync, readdirSync, copyFileSync} = require('node:fs');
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
