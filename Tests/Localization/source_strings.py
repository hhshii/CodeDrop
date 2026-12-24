"""Find every user-visible Chinese literal in the Swift sources, in String Catalog key form."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HAN = re.compile(r"[\u4e00-\u9fff]")

# Recognition data, not interface text.
DATA_FILES = {
    "OTPParser.swift", "OTPContextRanker.swift", "OTPLexiconAutomaton.swift", "OTPGBDTModel.swift",
    "OTPCandidateScorer.swift", "OTPText.swift", "AutoFillCodeStore.swift", "AppleIntelligenceOTP.swift",
}
# Interpolated integers; everything else is a string.
INTEGERS = re.compile(
    r"^(count|totalCount|allRecentCount|codes\.count|activeCount|storedCount|minutes?|seconds?|mins|secs|remaining"
    r"|elapsed(?: / 60)?|installed|latest|legacy|version|targetTemplateVersion|step\.rawValue \+ 1"
    r"|Step\.allCases\.count)$")
LITERAL = re.compile(r'"((?:\\\((?:[^()]|\([^()]*\))*\)|\\.|[^"\\\n])*)"')
# Lines whose Chinese is data or a developer-only log.
SKIP = re.compile(r'recordCopyStatus\(|^\s*///?|case \.(zhHans|zhHant|ja)|names\b|"验证码复制"'
                  r'|verbatim:|value == "|text\.contains')


def swift_files():
    for folder in ("CodeDrop", "CodeDropActivity", "CodeDropAutoFill", "Shared"):
        for path in sorted((ROOT / folder).glob("*.swift")):
            if path.name not in DATA_FILES:
                yield path


def catalog_key(literal):
    def specifier(match):
        expression = match.group(1)
        if expression.startswith("\\.$"):
            return "${" + expression[3:] + "}"
        return "%lld" if INTEGERS.match(expression) else "%@"

    key = re.sub(r"\\\(((?:[^()]|\([^()]*\))*)\)", specifier, literal)
    return key.replace('\\"', '"').replace("\\n", "\n")


def source_keys():
    """Return {key: "File.swift:line"}."""
    keys = {}
    for path in swift_files():
        data = False
        for number, line in enumerate(path.read_text().splitlines(), 1):
            # Keyword tables: multi-line array or dictionary literals of plain strings.
            if path.name == "CodeHistory.swift" and number > 66 or re.match(r"\s*\(\[", line):
                continue
            if SKIP.search(line):
                continue
            for match in LITERAL.finditer(line.split(" // ")[0]):
                if HAN.search(match.group(1)):
                    keys.setdefault(catalog_key(match.group(1)), f"{path.name}:{number}")
    return keys


if __name__ == "__main__":
    for key, place in source_keys().items():
        print(f"{place}\t{key!r}")
