%% Option 6: stratigraphic range estimation for grapheme entries and exits
% Treats each grapheme like a fossil taxon: its true period of use extends
% beyond its first and last observed occurrence by an amount that depends
% on how many occurrences there are. With n occurrences uniformly
% distributed over the true range and an observed range R, the one-sided
% confidence extension of one endpoint at confidence C is
%
%   r = R * ((1 - C)^(-1 / (n - 1)) - 1)          (Strauss and Sadler 1989)
%
% Sampling here is far from uniform in calendar time (three dense clusters
% of texts), so the calculation is done on the cumulative-sampling axis
% u(t) = fraction of texts dated at or before t (Marshall 1997). If a
% grapheme's presence per text were constant while it was in use, its
% occurrences would be uniform in u. Extensions are computed in u and
% mapped back to years by the inverse of u(t).
%
% An entry is "confirmed" when the extended first occurrence still lies
% after the corpus start, an exit when the extended last occurrence still
% lies before the corpus end. Otherwise the data are consistent with the
% grapheme having been in use across the whole corpus.
%
% An occurrence is a text containing the grapheme, placed at the text's
% interval midpoint. Token counts within a text play no role. Longer texts
% are more likely to contain any given rare sign, which this method ignores.
%
% Relevant caveat from the same literature: with sparse sampling, an abrupt
% end looks like a gradual decline in the last few occurrences (the
% Signor-Lipps effect). Range endpoints are the defensible quantity, the
% shape of the tail is not.

clc
close all

set(groot, 'defaultAxesFontName', 'Times New Roman');

saveFigures = false;
figurePosition = [1 1 17 10];

scriptDir = fileparts(mfilename('fullpath'));
jsonFile = fullfile(scriptDir, '..', 'corpus', 'corpus_frequency_mdc.json');
figureDir = fullfile(scriptDir, 'figures');
if saveFigures && ~exist(figureDir, 'dir')
	mkdir(figureDir);
end

% Analysis settings
minTexts = 5;				% graphemes in fewer texts get no range estimate
startYear = -Inf;			% texts with midpoints before this year are dropped (e.g. -2100 to leave out the Old Kingdom)
confidence = 0.95;			% one-sided confidence for each endpoint extension
centuryEdges = -2700:100:400;

epochNames = ["OK" "FIP" "MK" "SIP" "NK" "TIP" "LP" "GR"];
epochStarts = [-2686 -2160 -2055 -1650 -1550 -1069 -664 -332];


%% Load data

tla = load_tla_text_counts(jsonFile);
[C, N, a, b, mdc, textID, textMid] = build_text_sign_matrix(tla);

% Optional restriction of the corpus window. The Old Kingdom sample is
% small and of one kind (short administrative documents), so a sign absent
% there may be absent for reasons of genre rather than of time.
keepText = textMid >= startYear;
C = C(keepText, :);
N = N(keepText);
a = a(keepText);
b = b(keepText);
textID = textID(keepText);
textMid = textMid(keepText);

nTexts = numel(N);
nSigns = numel(mdc);
totalCount = full(sum(C, 1))';
nTextsPerSign = full(sum(C > 0, 1))';
bits = -log2(totalCount / sum(totalCount));

corpusStart = min(textMid);
corpusEnd = max(textMid);


%% Cumulative sampling axis
% u(t): fraction of texts with midpoint <= t. Ties are common (many texts
% share a dating), so the map from u back to years uses the unique
% midpoints with their cumulative fractions.

[midSorted, ~] = sort(textMid);
uAll = (1:nTexts)' / nTexts;
[uniqueMid, lastOfEach] = unique(midSorted, 'last');
uAtUnique = uAll(lastOfEach);

toU = @(years) interp1([corpusStart - 1; uniqueMid], [0; uAtUnique], years, 'previous', 'extrap');
toYears = @(u) interp1([0; uAtUnique], [corpusStart; uniqueMid], min(max(u, 0), 1), 'linear');

figure(1); clf;
stairs([corpusStart; uniqueMid], [0; uAtUnique], 'LineWidth', 1.25);
xlabel('Year');
ylabel('Fraction of texts dated at or before the year');
title('Cumulative sampling axis u(t)');
xline(epochStarts, ':', epochNames, 'LabelOrientation', 'horizontal');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, '06 Cumulative sampling.svg'), 'ContentType', 'vector');
end


%% Range extension per grapheme

estimate = nTextsPerSign >= minTexts;

firstYear = NaN(nSigns, 1);
lastYear = NaN(nSigns, 1);
firstU = NaN(nSigns, 1);
lastU = NaN(nSigns, 1);
extensionU = NaN(nSigns, 1);
firstExtYear = NaN(nSigns, 1);
lastExtYear = NaN(nSigns, 1);

for i = find(estimate)'
	occ = textMid(C(:, i) > 0);
	n = numel(occ);
	firstYear(i) = min(occ);
	lastYear(i) = max(occ);
	firstU(i) = toU(firstYear(i));
	lastU(i) = toU(lastYear(i));

	R = lastU(i) - firstU(i);
	extensionU(i) = R * ((1 - confidence)^(-1 / (n - 1)) - 1);

	firstExtYear(i) = toYears(firstU(i) - extensionU(i));
	lastExtYear(i) = toYears(lastU(i) + extensionU(i));
end

entryConfirmed = estimate & (firstU - extensionU) > 0;
exitConfirmed = estimate & (lastU + extensionU) < 1;

rangeClass = repmat("not estimated", nSigns, 1);
rangeClass(estimate) = "spans corpus";
rangeClass(entryConfirmed & ~exitConfirmed) = "entry";
rangeClass(~entryConfirmed & exitConfirmed) = "exit";
rangeClass(entryConfirmed & exitConfirmed) = "entry and exit";

summary = table(mdc, totalCount, nTextsPerSign, bits, rangeClass, firstYear, lastYear, ...
	firstExtYear, lastExtYear, extensionU, ...
	'VariableNames', {'mdc' 'totalCount' 'nTexts' 'bits' 'rangeClass' 'firstObserved' 'lastObserved' ...
	'firstExtended' 'lastExtended' 'extensionU'});
summary = summary(estimate, :);
summary = sortrows(summary, {'firstExtended' 'lastExtended'});

writetable(summary, fullfile(scriptDir, 'rise_and_fall_06_range_estimation.csv'), 'Encoding', 'UTF-8');
disp('Saved rise_and_fall_06_range_estimation.csv');

fprintf('\nRange classes (graphemes in >= %i texts):\n', minTexts);
disp(groupcounts(summary.rangeClass));


%% Range chart with confidence extensions
% Thick bar: observed range. Whiskers: extension to the confidence bound.
% Green: confirmed entry. Red: confirmed exit. Blue: both. Gray: consistent
% with use across the whole corpus.

classColors = containers.Map( ...
	{'spans corpus' 'entry' 'exit' 'entry and exit'}, ...
	{[0.6 0.6 0.6], [0.2 0.6 0.3], [0.8 0.3 0.2], [0.2 0.4 0.8]});

figure(2); clf;
hold on
for r = 1:height(summary)
	col = classColors(char(summary.rangeClass(r)));
	plot([summary.firstExtended(r) summary.lastExtended(r)], [r r], '-', 'Color', 0.5 * col + 0.5, 'LineWidth', 0.75);
	plot([summary.firstObserved(r) summary.lastObserved(r)], [r r], '-', 'Color', col, 'LineWidth', 2);
end
hold off
set(gca, 'YTick', 1:height(summary), 'YTickLabel', summary.mdc, 'FontSize', 4, 'YDir', 'reverse');
ylim([0 height(summary) + 1]);
xlim([corpusStart - 100, corpusEnd + 100]);
xlabel('Year', 'FontSize', 10);
title(sprintf('Observed ranges with %.0f%% confidence extensions', 100 * confidence), 'FontSize', 12);
xline(epochStarts, ':', epochNames, 'LabelOrientation', 'horizontal', 'FontSize', 8);

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', [1 1 17 40]);
	exportgraphics(gcf, fullfile(figureDir, '06 Ranges with extensions.svg'), 'ContentType', 'vector');
end


%% Confirmed entries and exits per century
% Placed at the extended endpoint, which is the latest (entry) or earliest
% (exit) year consistent with the data at the chosen confidence. Text
% density per century shown for reference.

isEntry = summary.rangeClass == "entry" | summary.rangeClass == "entry and exit";
isExit = summary.rangeClass == "exit" | summary.rangeClass == "entry and exit";
entries = histcounts(summary.firstExtended(isEntry), centuryEdges);
exits = histcounts(summary.lastExtended(isExit), centuryEdges);
textsPerCentury = histcounts(textMid, centuryEdges);
centuryMid = centuryEdges(1:end-1) + 50;

figure(3); clf;
yyaxis left
bar(centuryMid, entries, 1, 'FaceColor', [0.2 0.6 0.3], 'EdgeColor', 'none');
hold on
bar(centuryMid, -exits, 1, 'FaceColor', [0.8 0.3 0.2], 'EdgeColor', 'none');
hold off
ylabel('Confirmed entries (up) and exits (down)');
yyaxis right
plot(centuryMid, textsPerCentury, 'k-', 'LineWidth', 1);
ylabel('Texts per century');
xlabel('Year');
title('Confirmed grapheme entries and exits per century');
xline(epochStarts, ':', epochNames, 'LabelOrientation', 'horizontal');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, '06 Confirmed turnover.svg'), 'ContentType', 'vector');
end


%% Extension length against number of occurrences
% Shows how quickly the confidence extension shrinks with n. Graphemes in
% few texts cannot have confirmed endpoints whatever their pattern.

figure(4); clf;
scatter(summary.nTexts, summary.lastExtended - summary.lastObserved, 12, 'filled', 'MarkerFaceAlpha', 0.5);
set(gca, 'XScale', 'log');
xlabel('Texts containing the grapheme');
ylabel('Extension beyond last occurrence (years)');
title('Confidence extension against evidence');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, '06 Extension vs evidence.svg'), 'ContentType', 'vector');
end


%% Console listing of confirmed entries and exits

fprintf('\nConfirmed entries, latest by first attestation:\n');
disp(sortrows(summary(isEntry, {'mdc' 'nTexts' 'bits' 'firstObserved' 'firstExtended' 'rangeClass'}), 'firstObserved', 'descend'));

fprintf('\nConfirmed exits, earliest by last attestation:\n');
disp(sortrows(summary(isExit, {'mdc' 'nTexts' 'bits' 'lastObserved' 'lastExtended' 'rangeClass'}), 'lastObserved', 'ascend'));
