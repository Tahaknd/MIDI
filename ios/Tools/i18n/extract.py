# Swift kaynaklarından kullanıcıya görünen metin anahtarlarını çıkarır (gen_xcstrings.py tarafından çağrılır)
import re, glob, json, sys
keys = {}
pat_ctx = re.compile(r'(?:Text|Button|Toggle|Picker|Section|Label|navigationTitle|LabeledContent|TextField|caption:|label:|String\(localized:)\s*\(?\s*"((?:[^"\\]|\\.)*)"')
for f in glob.glob('**/*.swift', recursive=True):
    src = open(f).read()
    for m in pat_ctx.finditer(src):
        k = m.group(1)
        # interpolations -> format specifiers
        def repl(mm):
            inner = mm.group(1)
            if re.search(r'Int\(|\$0|repeatBpm|added|\bn\b', inner) and 'names[' not in inner and 'label(' not in inner and 'lastPathComponent' not in inner and 'joined' not in inner and 'ByteCount' not in inner:
                return '%lld'
            return '%@'
        k2 = re.sub(r'\\\((.*?\)?)\)(?=[^)]|$)', repl, k)
        if k2.strip() and not re.fullmatch(r'[%@lld\s]+', k2):
            keys.setdefault(k2, set()).add(f)
for k in sorted(keys): print(repr(k))
print(len(keys), file=sys.stderr)
