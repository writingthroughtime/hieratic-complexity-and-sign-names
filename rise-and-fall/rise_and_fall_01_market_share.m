%% Market share of hieratic graphemes over time, from TLA per-text counts
% Each TLA text j carries a date interval [a_j, b_j] and a count of every
% sign it contains. The share of grapheme g at year t is estimated as
%
%   share_g(t) = sum_j c_gj K_j(t)  /  sum_j N_j K_j(t)
%
% where c_gj is the count of g in text j, N_j is the total number of signs
% in text j, and K_j(t) is the text's date kernel: a uniform density over
% its interval (1/width inside, 0 outside), optionally blurred with a
% Gaussian of width kernelBlur years. Each text therefore contributes its
% signs spread evenly across the years it could have been written, and the
% share is the ratio of the grapheme's expected signs per year to all
% expected signs per year. With exact dates this reduces to the exact
% per-year proportion. No binning, no fitted curve: the only free choice is
% kernelBlur, and 0 gives the raw sum of rectangles.
%
% Per grapheme the script also produces one coarse number each for rise and
% fall (slope of log2 share against time, in doublings per millennium,
% weighted by how much evidence exists at each year) and for constancy
% (weighted standard deviation of log2 share). These are meant as sorting
% keys for finding interesting trajectories, in the same spirit as the
% complexity slope in change_in_complexity_tests.m.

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
kernelBlur = 300;			% Gaussian blur of each text's date rectangle, in years (0 = none)
textWeighting = "signs";	% "signs": each sign token counts once. "texts": each text counts once.
minTotalCount = 200;		% graphemes with fewer tokens in the whole corpus are dropped from plots
minTexts = 10;				% graphemes attested in fewer texts are dropped from plots
gridStep = 1;				% years between evaluation points
nHighlight = 12;			% curves per highlight figure

% Approximate epoch boundaries for plot annotation (from dates.csv)
epochNames = ["OK" "FIP" "MK" "SIP" "NK" "TIP" "LP" "GR"];
epochStarts = [-2686 -2160 -2055 -1650 -1550 -1069 -664 -332];


%% Load TLA counts

tla = load_tla_text_counts(jsonFile);

% Drop keys that are not signs
tla = tla(~contains(tla.mdc, "?"), :);


%% Build text x grapheme count matrix

[textID, ~, textIdx] = unique(tla.textID, 'stable');
[mdc, ~, signIdx] = unique(tla.mdc);

nTexts = numel(textID);
nSigns = numel(mdc);

C = sparse(textIdx, signIdx, tla.count, nTexts, nSigns);	% counts, texts x graphemes
N = full(sum(C, 2));										% signs per text

% One date interval per text
[~, firstRow] = unique(textIdx, 'first');
a = tla.dateNotBefore(firstRow);
b = tla.dateNotAfter(firstRow);
textScript = tla.script(firstRow);
textMid = (a + b) / 2;

fprintf('%i texts, %i graphemes, %i tokens\n', nTexts, nSigns, full(sum(N)));
fprintf('Text date widths: median %i years, max %i years\n', median(b - a), max(b - a));


%% Date kernel for every text

t = (min(a):gridStep:max(b));		% year grid, 1 x nGrid
nGrid = numel(t);

width = b - a + 1;					% inclusive year count of each interval

if kernelBlur > 0
	% Uniform rectangle convolved with a Gaussian: difference of two normal CDFs
	upper = 0.5 * erfc(-((b + 0.5) - t) / (kernelBlur * sqrt(2)));
	lower = 0.5 * erfc(-((a - 0.5) - t) / (kernelBlur * sqrt(2)));
	K = (upper - lower) ./ width;
else
	K = double(t >= a & t <= b) ./ width;
end
% K is nTexts x nGrid, each row integrates to 1 over the grid (in years)


%% Share curves

switch textWeighting
	case "signs"
		rowWeight = ones(nTexts, 1);
	case "texts"
		rowWeight = 1 ./ N;
end

numerator = (C .* rowWeight)' * K;			% nSigns x nGrid, expected tokens of g per year
evidence = (N .* rowWeight)' * K;			% 1 x nGrid, expected tokens per year, all signs
share = full(numerator) ./ evidence;		% nSigns x nGrid

textsCovering = sum(K > 0, 1);				% texts whose interval reaches each year


%% Per-grapheme summary numbers

totalCount = full(sum(C, 1))';
nTextsPerSign = full(sum(C > 0, 1))';
overallShare = totalCount / sum(totalCount);
bits = -log2(overallShare);

firstMid = zeros(nSigns, 1);
lastMid = zeros(nSigns, 1);
peakShare = zeros(nSigns, 1);
peakDate = zeros(nSigns, 1);
slope = zeros(nSigns, 1);
spread = zeros(nSigns, 1);

shareFloor = 0.5 * min(share(share > 0), [], 'all');	% stands in for zero in the log2 regression
w = evidence(:);
X = [ones(nGrid, 1), t(:) / 1000];						% time in millennia

for i = 1:nSigns
	present = C(:, i) > 0;
	firstMid(i) = min(textMid(present));
	lastMid(i) = max(textMid(present));

	[peakShare(i), iPeak] = max(share(i, :));
	peakDate(i) = t(iPeak);

	% Weighted regression of log2 share on time: doublings per millennium
	y = log2(max(share(i, :), shareFloor))';
	beta = (X' * (w .* X)) \ (X' * (w .* y));
	slope(i) = beta(2);

	% Weighted standard deviation of log2 share: 0 means perfectly constant
	yMean = sum(w .* y) / sum(w);
	spread(i) = sqrt(sum(w .* (y - yMean).^2) / sum(w));
end

summary = table(mdc, totalCount, nTextsPerSign, bits, firstMid, lastMid, ...
	peakDate, peakShare, slope, spread);
summary = sortrows(summary, 'slope', 'descend');

writetable(summary, fullfile(scriptDir, 'rise_and_fall_summary.csv'), 'Encoding', 'UTF-8');
disp('Saved rise_and_fall_summary.csv');


%% Selection for plotting

keep = totalCount >= minTotalCount & nTextsPerSign >= minTexts;
fprintf('Plotting %i of %i graphemes (>= %i tokens, >= %i texts)\n', ...
	sum(keep), nSigns, minTotalCount, minTexts);

% One random color per grapheme, fixed seed so reruns give the same colors.
% Random assignment keeps neighboring curves distinguishable, which a
% colormap keyed to a sorted quantity does not.
rng(1);
lineColor = hsv(nSigns);
lineColor = lineColor(randperm(nSigns), :) * 0.85;


%% Evidence over time

figure(1); clf;
yyaxis left
plot(t, evidence, 'LineWidth', 1);
ylabel('Expected sign tokens per year');
yyaxis right
plot(t, textsCovering, 'LineWidth', 1);
ylabel('Texts whose date range covers the year');
xlabel('Year');
title(sprintf('Evidence over time (kernel blur %i years)', kernelBlur));
xline(epochStarts, ':', epochNames, 'LabelOrientation', 'horizontal');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, 'Evidence over time.svg'), 'ContentType', 'vector');
end


%% All share curves

figure(2); clf;
hold on
idx = find(keep);
for i = idx'
	plot(t, share(i, :), 'Color', lineColor(i, :), 'LineWidth', 0.75);
	text(peakDate(i), peakShare(i), mdc(i), 'FontSize', 6, ...
		'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom');
end
hold off
xlabel('Year');
ylabel('Share of all sign tokens');
title('Grapheme market share over time');
xline(epochStarts, ':', epochNames, 'LabelOrientation', 'horizontal');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, 'All share curves.svg'), 'ContentType', 'vector');
end


%% Highlight figures: risers, fallers, constants, latecomers, early exits
% Each panel is its own figure. Labels sit at the curve's peak.

plotted = summary(ismember(summary.mdc, mdc(keep)), :);

highlights = {
	'Steepest risers',		sortrows(plotted, 'slope', 'descend')
	'Steepest fallers',		sortrows(plotted, 'slope', 'ascend')
	'Most constant',		sortrows(plotted, 'spread', 'ascend')
	'Latest first attestation',	sortrows(plotted, 'firstMid', 'descend')
	'Earliest last attestation',	sortrows(plotted, 'lastMid', 'ascend')
};

for h = 1:size(highlights, 1)
	figure(10 + h); clf;
	hold on
	sel = highlights{h, 2}(1:min(nHighlight, height(plotted)), :);
	for r = 1:height(sel)
		i = find(mdc == sel.mdc(r));
		plot(t, share(i, :), 'Color', lineColor(i, :), 'LineWidth', 1.25);
		text(peakDate(i), peakShare(i), mdc(i), 'FontSize', 8, ...
			'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom');
	end
	hold off
	xlabel('Year');
	ylabel('Share of all sign tokens');
	title(highlights{h, 1});
	xline(epochStarts, ':', epochNames, 'LabelOrientation', 'horizontal');
	grid on

	if saveFigures
		set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
		exportgraphics(gcf, fullfile(figureDir, [highlights{h, 1} '.svg']), 'ContentType', 'vector');
	end
end

%%
constants = highlights{3,2};
clc
sprintf('%s-!\n', constants.mdc)


%% Console listing of the same highlights

for h = 1:size(highlights, 1)
	fprintf('\n%s\n', highlights{h, 1});
	sel = highlights{h, 2}(1:min(nHighlight, height(plotted)), :);
	disp(sel(:, {'mdc' 'totalCount' 'nTextsPerSign' 'bits' 'firstMid' 'lastMid' 'peakDate' 'slope' 'spread'}));
end


%% Settings for the range, inventory, and band figures
% These cells use the per-text attestations directly and do not depend on
% kernelBlur. A grapheme's observed range runs from the midpoint of the
% earliest text containing it to the midpoint of the latest (firstMid,
% lastMid). The thin line behind each bar extends to the earliest possible
% and latest possible year of those texts (dateNotBefore, dateNotAfter).

minTextsRange = 3;			% graphemes attested in fewer texts are left off the range chart
centuryEdges = -2700:100:400;	% bins for the turnover figure
shareCut = 1e-4;			% below this a share curve is not drawn on the log axis
bandEdges = [1 0.02 0.005 0.001 0];	% overall-share bands for the band figures, descending


%% Attestation ranges per grapheme

earliestPossible = zeros(nSigns, 1);
latestPossible = zeros(nSigns, 1);
for i = 1:nSigns
	present = C(:, i) > 0;
	earliestPossible(i) = min(a(present));
	latestPossible(i) = max(b(present));
end

inRange = nTextsPerSign >= minTextsRange;
[~, rangeOrder] = sortrows([firstMid lastMid], [1 2]);
rangeOrder = rangeOrder(inRange(rangeOrder));
nRange = numel(rangeOrder);

fprintf('Range chart: %i graphemes with >= %i texts\n', nRange, minTextsRange);


%% Range chart
% One row per grapheme, sorted by first attestation. Thick bar: midpoint
% range. Thin line: earliest to latest possible year. Dots: midpoints of the
% individual texts containing the sign, so sparse evidence is visible.
% Color: information content, dark = frequent.

figure(20); clf;
hold on
bitsAll = [min(bits(inRange)) max(bits(inRange))];
cmapRange = flipud(parula(256));
for r = 1:nRange
	i = rangeOrder(r);
	col = cmapRange(1 + round(255 * (bits(i) - bitsAll(1)) / diff(bitsAll)), :);
	plot([earliestPossible(i) latestPossible(i)], [r r], '-', 'Color', [0.85 0.85 0.85], 'LineWidth', 0.5);
	plot([firstMid(i) lastMid(i)], [r r], '-', 'Color', col, 'LineWidth', 2);
	present = find(C(:, i) > 0);
	plot(textMid(present), r * ones(size(present)), '.', 'Color', col, 'MarkerSize', 4);
end
hold off
set(gca, 'YTick', 1:nRange, 'YTickLabel', mdc(rangeOrder), 'FontSize', 4, 'YDir', 'reverse');
ylim([0 nRange + 1]);
xlabel('Year', 'FontSize', 10);
title('Attestation ranges of hieratic graphemes (TLA)', 'FontSize', 12);
xline(epochStarts, ':', epochNames, 'LabelOrientation', 'horizontal', 'FontSize', 8);
colormap(gca, cmapRange);
cb = colorbar;
caxis(bitsAll);
cb.Label.String = 'Information content (bits)';

if true%saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', [1 1 17 40]);
	exportgraphics(gcf, fullfile(figureDir, 'Attestation ranges.svg'), 'ContentType', 'vector');
end


%% Inventory size over time
% Range-through count: graphemes whose midpoint range covers the year.
% Compared with the number of texts whose date range covers the year, since
% the observed inventory can only be as large as the sampling allows.

inventory = zeros(size(t));
for i = find(inRange)'
	inventory = inventory + (t >= firstMid(i) & t <= lastMid(i));
end

figure(21); clf;
yyaxis left
plot(t, inventory, 'LineWidth', 1.25);
ylabel('Graphemes in use (range-through)');
yyaxis right
plot(t, textsCovering, 'LineWidth', 1);
ylabel('Texts whose date range covers the year');
xlabel('Year');
title('Size of the hieratic grapheme inventory over time');
xline(epochStarts, ':', epochNames, 'LabelOrientation', 'horizontal');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, 'Inventory size.svg'), 'ContentType', 'vector');
end


%% Turnover per century
% Entries: graphemes whose first attestation midpoint falls in the century.
% Exits: graphemes whose last attestation midpoint falls in the century,
% drawn downward. Texts per century (by midpoint) drawn as a line for
% reference, since entries and exits pile up wherever sampling is dense and
% at the two edges of the corpus.

entries = histcounts(firstMid(inRange), centuryEdges);
exits = histcounts(lastMid(inRange), centuryEdges);
textsPerCentury = histcounts(textMid, centuryEdges);
centuryMid = centuryEdges(1:end-1) + 50;

figure(22); clf;
yyaxis left
bar(centuryMid, entries, 1, 'FaceColor', [0.2 0.6 0.3], 'EdgeColor', 'none');
hold on
bar(centuryMid, -exits, 1, 'FaceColor', [0.8 0.3 0.2], 'EdgeColor', 'none');
hold off
ylabel('Entries (up) and exits (down) per century');
yyaxis right
plot(centuryMid, textsPerCentury, 'k-', 'LineWidth', 1);
ylabel('Texts per century (by midpoint)');
xlabel('Year');
title('Grapheme turnover per century');
xline(epochStarts, ':', epochNames, 'LabelOrientation', 'horizontal');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, 'Turnover per century.svg'), 'ContentType', 'vector');
end


%% All share curves on a log axis, with a floor
% Same curves as figure 2. Values below shareCut are removed so the line
% stops rather than running off toward zero where smoothing produced tails.

shareLog = share;
shareLog(shareLog < shareCut) = NaN;

figure(3); clf;
hold on
for i = find(keep)'
	plot(t, shareLog(i, :), 'Color', lineColor(i, :), 'LineWidth', 0.75);
	text(peakDate(i), peakShare(i), mdc(i), 'FontSize', 6, ...
		'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom');
end
hold off
set(gca, 'YScale', 'log');
ylim([shareCut 0.1]);
xlabel('Year');
ylabel('Share of all sign tokens');
title(sprintf('Grapheme market share over time (log axis, floor %g)', shareCut));
xline(epochStarts, ':', epochNames, 'LabelOrientation', 'horizontal');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, 'All share curves log.svg'), 'ContentType', 'vector');
end


%% Share curves by frequency band
% Graphemes split by overall share so that each band gets its own linear
% axis. The top band is the phonogram and stroke inventory, whose curves
% track orthography. Entries and exits of the inventory sit in the lower
% bands.

for k = 1:numel(bandEdges) - 1
	inBand = keep & overallShare <= bandEdges(k) & overallShare > bandEdges(k + 1);
	if ~any(inBand)
		continue
	end

	figure(30 + k); clf;
	hold on
	for i = find(inBand)'
		plot(t, share(i, :), 'Color', lineColor(i, :), 'LineWidth', 1);
		text(peakDate(i), peakShare(i), mdc(i), 'FontSize', 7, ...
			'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom');
	end
	hold off
	xlabel('Year');
	ylabel('Share of all sign tokens');
	title(sprintf('Overall share %g to %g (%i graphemes)', bandEdges(k + 1), bandEdges(k), sum(inBand)));
	xline(epochStarts, ':', epochNames, 'LabelOrientation', 'horizontal');
	grid on

	if saveFigures
		set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
		exportgraphics(gcf, fullfile(figureDir, sprintf('Share band %i.svg', k)), 'ContentType', 'vector');
	end
end
