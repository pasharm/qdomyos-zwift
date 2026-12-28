# test only (T-1322): the watch app does not use the swift-protobuf package of the iPhone app, and
# xcodebuild -target refuses a project with packages; removes the references to it from the lists
import sys

path = sys.argv[1]
ids = ('8730A3892B404081007E336D', '8730A38A2B404081007E336D', '8730A38C2B404081007E336D', '8730A38E2B404081007E336D')
lines = open(path, encoding='utf-8').read().splitlines(keepends=True)
kept = [l for l in lines if not (l.strip().startswith(ids) and l.rstrip().endswith('*/,'))]
removed = len(lines) - len(kept)
assert removed == 4, removed
open(path, 'w', encoding='utf-8').write(''.join(kept))
print('package references removed:', removed)
