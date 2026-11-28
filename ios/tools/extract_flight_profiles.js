// Keep the native aircraft parameters byte-for-byte aligned with the browser
// game's real flight profiles. Run after updating index.html.
const fs = require('fs');
const path = require('path');
const root = path.resolve(__dirname, '../..');
const source = fs.readFileSync(path.join(root, 'index.html'), 'utf8');
const beginning = source.indexOf('const transport = {');
const ending = source.indexOf('const airlineChoices=', beginning);
if (beginning < 0 || ending < 0) throw new Error('Browser flight profiles not found');
const formula = source.slice(beginning, ending);
const profiles = new Function(`${formula}\nreturn profiles;`)();
const target = path.join(root, 'ios/Resources/browser-flight-profiles.json');
fs.writeFileSync(target, JSON.stringify(profiles, null, 2) + '\n');
console.log(`Exported ${Object.keys(profiles).length} original aircraft physics profiles to ${target}`);
