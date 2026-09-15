function tla = load_tla_text_counts(jsonFile)
%% Parse corpus_frequency_mdc.json into one long table of per-text sign counts
% Usage:
%   tla = load_tla_text_counts('../corpus/corpus_frequency_mdc.json')
%
% Output table columns (one row per text x grapheme):
%   textID          TLA text URL
%   dateNotBefore   earliest possible year of the text (negative = BCE)
%   dateNotAfter    latest possible year of the text
%   script          TLA script label (Althieratisch, Mittelhieratisch, ...)
%   mdc             Manuel de Codage key exactly as it appears in the JSON
%   count           number of occurrences of that sign in that text
%
% The file is parsed with regular expressions instead of jsondecode because
% jsondecode passes object keys through matlab.lang.makeValidName, which
% mangles hyphenated ligature keys ("M1-M3") and single Unicode hieroglyph
% keys, and can merge distinct keys into one field. The regexp relies on the
% pretty-printed layout of the file (one key per line, fixed field order
% dateNotBefore, dateNotAfter, script, sentenceGlyphs), which is how
% tla_keys_to_mdc.py writes it.

raw = fileread(jsonFile, 'Encoding', 'UTF-8');

textPattern = ['"(https://thesaurus-linguae-aegyptiae\.de/text/[^"]+)":\s*\{\s*' ...
	'"dateNotBefore":\s*(-?\d+),\s*' ...
	'"dateNotAfter":\s*(-?\d+),\s*' ...
	'"script":\s*"([^"]*)",\s*' ...
	'"sentenceGlyphs":\s*\{([^}]*)\}'];

blocks = regexp(raw, textPattern, 'tokens');
nTexts = numel(blocks);

textID = strings(0,1);
dateNotBefore = zeros(0,1);
dateNotAfter = zeros(0,1);
script = strings(0,1);
mdc = strings(0,1);
count = zeros(0,1);

for i = 1:nTexts
	b = blocks{i};
	pairs = regexp(b{5}, '"([^"]+)":\s*(\d+)', 'tokens');
	k = numel(pairs);
	if k == 0
		continue
	end
	pairs = vertcat(pairs{:});

	textID = [textID; repmat(string(b{1}), k, 1)];
	dateNotBefore = [dateNotBefore; repmat(str2double(b{2}), k, 1)];
	dateNotAfter = [dateNotAfter; repmat(str2double(b{3}), k, 1)];
	script = [script; repmat(string(b{4}), k, 1)];
	mdc = [mdc; string(pairs(:,1))];
	count = [count; str2double(string(pairs(:,2)))];
end

tla = table(textID, dateNotBefore, dateNotAfter, script, mdc, count);

fprintf('Parsed %i texts, %i text x sign rows, %i distinct MdC keys, %i sign tokens\n', ...
	nTexts, height(tla), numel(unique(tla.mdc)), sum(tla.count));

end
