// Traditional -> Simplified Chinese through the system ICU transform ("Hant-Hans").
// Usage: osascript -l JavaScript hans.js "繁體" "字串" ...   prints a JSON array.
ObjC.import('Foundation');
function run(argv) {
  const out = argv.map(s =>
    ObjC.unwrap($.NSString.stringWithString(s).stringByApplyingTransformReverse('Hant-Hans', false))
  );
  return JSON.stringify(out);
}
