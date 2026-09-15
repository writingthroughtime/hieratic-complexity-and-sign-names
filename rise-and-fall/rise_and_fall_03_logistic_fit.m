%% Option 3: parametric interval-censored likelihood of the conditional
% For each grapheme g the share p_g(t) = P(token = g | year t) is modeled
% on the logit scale as a polynomial in time, and each text contributes a
% binomial likelihood for its c_gj tokens of g out of N_j tokens, with the
% success probability averaged over the text's date interval:
%
%   pbar_gj = (1 / (b_j - a_j)) * integral_{a_j}^{b_j} p_g(t) dt
%   loglik_g = sum_j [ c_gj log pbar_gj + (N_j - c_gj) log(1 - pbar_gj) ]
%
% The integral is a Gauss-Legendre average over the interval, which is the
% expectation of p_g under a uniform date prior on [a_j, b_j]. Wide
% intervals therefore say little about timing on their own, as they should.
%
% Three nested models are fitted per grapheme and compared by AIC:
%   constant   logit p = t1                     stable
%   logistic   logit p = t1 + t2 s              rise or fall
%   quadratic  logit p = t1 + t2 s + t3 s^2     rise then fall, or the reverse
% where s is time in millennia, centered. The slope t2 / ln 2 is the change
% in log2 odds per millennium, which for small shares is close to doublings
% of share per millennium, the same unit as the slope in
% rise_and_fall_01_market_share.m.
%
% Standard errors come from the inverse numerical Hessian at the optimum
% (token-level, so they ignore text clustering) and optionally from a
% cluster bootstrap over texts (nBoot > 0), which respects it.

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
minTotalCount = 50;		% graphemes with fewer tokens are not fitted
minTexts = 5;			% graphemes in fewer texts are not fitted
nNodes = 8;				% Gauss-Legendre nodes per date interval
tCenter = -1200;		% year subtracted before scaling time to millennia
deltaAIC = 2;			% a richer model must beat the simpler one by this much
nBoot = 0;				% cluster-bootstrap replicates over texts (0 = skip, 200 is reasonable)
nHighlight = 12;		% curves per highlight figure
gridStep = 5;			% years between plotted points

epochNames = ["OK" "FIP" "MK" "SIP" "NK" "TIP" "LP" "GR"];
epochStarts = [-2686 -2160 -2055 -1650 -1550 -1069 -664 -332];


%% Load data and build the text x grapheme matrix

tla = load_tla_text_counts(jsonFile);
[C, N, a, b, mdc, textID, textMid] = build_text_sign_matrix(tla);

nTexts = numel(N);
nSigns = numel(mdc);

totalCount = full(sum(C, 1))';
nTextsPerSign = full(sum(C > 0, 1))';
bits = -log2(totalCount / sum(totalCount));

fitMask = totalCount >= minTotalCount & nTextsPerSign >= minTexts;
fprintf('Fitting %i of %i graphemes\n', sum(fitMask), nSigns);


%% Quadrature nodes for every text interval

[tq, wq] = interval_quadrature(a, b, nNodes);
sq = (tq - tCenter) / 1000;					% nTexts x nNodes, in centered millennia

t = (min(a):gridStep:max(b));
s = (t - tCenter) / 1000;

% Raw sum-of-rectangles share on the grid, as a backdrop for the fits
width = b - a + 1;
K = double(t >= a & t <= b) ./ width;
rawShare = full(C' * K) ./ (N' * K);


%% Model definitions
% Each model maps a parameter vector to logit p at the quadrature nodes.
% pbar is the weighted average of p over each interval.

sigmoid = @(z) 1 ./ (1 + exp(-z));
eta = @(theta, s) logit_poly(theta, s);
pbarOf = @(theta) sum(wq .* sigmoid(eta(theta, sq)), 2);

nll = @(theta, c) -sum(c .* log(max(pbarOf(theta), 1e-12)) ...
	+ (N - c) .* log(max(1 - pbarOf(theta), 1e-12)));

opts = optimset('Display', 'off', 'MaxFunEvals', 4000, 'MaxIter', 4000, 'TolX', 1e-7, 'TolFun', 1e-7);


%% Fit the three models per grapheme

modelNames = ["stable" "logistic" "quadratic"];
nParams = [1 2 3];

theta = cell(nSigns, 3);
aic = NaN(nSigns, 3);
se = cell(nSigns, 3);

fitIdx = find(fitMask)';
for i = fitIdx
	c = full(C(:, i));

	% Constant model has a closed form
	p0 = sum(c) / sum(N);
	th1 = log(p0 / (1 - p0));
	theta{i, 1} = th1;
	aic(i, 1) = 2 * nll(th1, c) + 2 * nParams(1);

	% Logistic, started from the constant fit
	[th2, f2] = fminsearch(@(th) nll(th, c), [th1 0], opts);
	theta{i, 2} = th2;
	aic(i, 2) = 2 * f2 + 2 * nParams(2);

	% Quadratic, started from the logistic fit
	[th3, f3] = fminsearch(@(th) nll(th, c), [th2 0], opts);
	theta{i, 3} = th3;
	aic(i, 3) = 2 * f3 + 2 * nParams(3);

	% Standard errors from the numerical Hessian of the negative log likelihood
	for m = 2:3
		H = numerical_hessian(@(th) nll(th, c), theta{i, m});
		se{i, m} = sqrt(max(diag(pinv(H)), 0))';
	end

	if mod(find(fitIdx == i), 50) == 0
		fprintf('  %i / %i\n', find(fitIdx == i), numel(fitIdx));
	end
end


%% Model selection and derived quantities

bestModel = strings(nSigns, 1);
class = strings(nSigns, 1);
slope = NaN(nSigns, 1);			% log2 odds change per millennium, from the logistic fit
slopeSE = NaN(nSigns, 1);
curvature = NaN(nSigns, 1);		% quadratic coefficient, from the quadratic fit
extremeYear = NaN(nSigns, 1);	% year of the fitted peak or trough (quadratic only)
crossYear = NaN(nSigns, 1);		% year where the fitted curve crosses halfway between its start and end values
shareStart = NaN(nSigns, 1);
shareEnd = NaN(nSigns, 1);
fitted = NaN(nSigns, numel(t));

for i = fitIdx
	% Prefer the simpler model unless the richer one wins by deltaAIC
	m = 1;
	if aic(i, 2) < aic(i, 1) - deltaAIC
		m = 2;
	end
	if aic(i, 3) < aic(i, m) - deltaAIC
		m = 3;
	end
	bestModel(i) = modelNames(m);

	th = theta{i, m};
	fitted(i, :) = sigmoid(eta(th, s));
	shareStart(i) = fitted(i, 1);
	shareEnd(i) = fitted(i, end);

	slope(i) = theta{i, 2}(2) / log(2);
	slopeSE(i) = se{i, 2}(2) / log(2);
	curvature(i) = theta{i, 3}(3);

	switch m
		case 1
			class(i) = "stable";
		case 2
			if th(2) > 0
				class(i) = "rise";
			else
				class(i) = "fall";
			end
		case 3
			extremeYear(i) = tCenter + 1000 * (-th(2) / (2 * th(3)));
			if th(3) < 0
				class(i) = "rise-fall";
			else
				class(i) = "fall-rise";
			end
	end

	halfway = (shareStart(i) + shareEnd(i)) / 2;
	k = find(sign(fitted(i, :) - halfway) ~= sign(fitted(i, 1) - halfway), 1);
	if ~isempty(k)
		crossYear(i) = t(k);
	end
end

summary = table(mdc, totalCount, nTextsPerSign, bits, bestModel, class, ...
	aic(:, 1), aic(:, 2), aic(:, 3), slope, slopeSE, curvature, ...
	crossYear, extremeYear, shareStart, shareEnd, ...
	'VariableNames', {'mdc' 'totalCount' 'nTexts' 'bits' 'bestModel' 'class' ...
	'aicStable' 'aicLogistic' 'aicQuadratic' 'slope' 'slopeSE' 'curvature' ...
	'crossYear' 'extremeYear' 'shareStart' 'shareEnd'});
summary = summary(fitMask, :);
summary = sortrows(summary, 'slope', 'descend');

fprintf('\nClass counts:\n');
disp(groupcounts(summary.class));


%% Cluster bootstrap over texts (optional)
% Texts are resampled with replacement and the logistic model refitted, so
% the spread of the slope reflects between-text variation rather than
% token-level binomial noise. Slow: nBoot fits per grapheme.

if nBoot > 0
	rng(1);
	bootSlope = NaN(nSigns, nBoot);
	for r = 1:nBoot
		pick = randi(nTexts, nTexts, 1);
		Cb = C(pick, :);
		Nb = N(pick);
		wqb = wq(pick, :);
		sqb = sq(pick, :);
		pbarB = @(th) sum(wqb .* sigmoid(eta(th, sqb)), 2);
		nllB = @(th, c) -sum(c .* log(max(pbarB(th), 1e-12)) + (Nb - c) .* log(max(1 - pbarB(th), 1e-12)));
		for i = fitIdx
			thb = fminsearch(@(th) nllB(th, full(Cb(:, i))), theta{i, 2}, opts);
			bootSlope(i, r) = thb(2) / log(2);
		end
		fprintf('bootstrap %i / %i\n', r, nBoot);
	end
	slopeBootSE = std(bootSlope, 0, 2);
	[~, loc] = ismember(summary.mdc, mdc);
	summary.slopeBootSE = slopeBootSE(loc);
end

writetable(summary, fullfile(scriptDir, 'rise_and_fall_03_logistic_fit.csv'), 'Encoding', 'UTF-8');
disp('Saved rise_and_fall_03_logistic_fit.csv');


%% Colors

rng(1);
lineColor = hsv(nSigns);
lineColor = lineColor(randperm(nSigns), :) * 0.85;


%% Highlight figures: fitted curve over the raw rectangle share
% Thin line: raw sum-of-rectangles share (no smoothing). Thick line: fitted
% model. Label at the fitted curve's maximum.

highlights = {
	'Steepest risers (logistic slope)',		sortrows(summary(summary.class == "rise", :), 'slope', 'descend')
	'Steepest fallers (logistic slope)',	sortrows(summary(summary.class == "fall", :), 'slope', 'ascend')
	'Rise then fall (quadratic)',			sortrows(summary(summary.class == "rise-fall", :), 'curvature', 'ascend')
	'Fall then rise (quadratic)',			sortrows(summary(summary.class == "fall-rise", :), 'curvature', 'descend')
	'Stable (constant model preferred)',	sortrows(summary(summary.class == "stable", :), 'totalCount', 'descend')
};

for h = 1:size(highlights, 1)
	sel = highlights{h, 2};
	sel = sel(1:min(nHighlight, height(sel)), :);
	if isempty(sel)
		continue
	end

	figure(h); clf;
	hold on
	for r = 1:height(sel)
		i = find(mdc == sel.mdc(r));
		plot(t, rawShare(i, :), '-', 'Color', 0.4 * lineColor(i, :) + 0.6, 'LineWidth', 0.5);
		plot(t, fitted(i, :), '-', 'Color', lineColor(i, :), 'LineWidth', 1.5);
		[yMax, kMax] = max(fitted(i, :));
		text(t(kMax), yMax, mdc(i), 'FontSize', 8, ...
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
		exportgraphics(gcf, fullfile(figureDir, ['03 ' highlights{h, 1} '.svg']), 'ContentType', 'vector');
	end
end


%% Slope against information content, colored by class

classNames = ["stable" "rise" "fall" "rise-fall" "fall-rise"];
classColors = [0.5 0.5 0.5; 0.2 0.6 0.3; 0.8 0.3 0.2; 0.2 0.4 0.8; 0.8 0.6 0.1];

figure(10); clf;
hold on
for k = 1:numel(classNames)
	sel = summary(summary.class == classNames(k), :);
	scatter(sel.bits, sel.slope, 18, classColors(k, :), 'filled', 'DisplayName', classNames(k));
end
hold off
xlabel('Information content (bits)');
ylabel('Logistic slope (log2 odds per millennium)');
title('Rise and fall against information content');
legend('Location', 'best');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, '03 Slope vs information.svg'), 'ContentType', 'vector');
end


%% Slope with its standard error, all fitted graphemes
% Graphemes sorted by slope. Error bars are the Hessian SE (token-level).
% The bootstrap SE, when computed, is the honest one and is usually wider.

figure(11); clf;
[~, order] = sort(summary.slope);
errorbar(1:height(summary), summary.slope(order), 1.96 * summary.slopeSE(order), '.', 'CapSize', 0);
hold on
if nBoot > 0
	errorbar(1:height(summary), summary.slope(order), 1.96 * summary.slopeBootSE(order), '.', 'CapSize', 0, 'Color', [0.8 0.3 0.2]);
end
yline(0, '-');
hold off
xlabel('Graphemes, sorted');
ylabel('Logistic slope with 95% interval');
title('Logistic slope per grapheme');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, '03 Slopes with intervals.svg'), 'ContentType', 'vector');
end


%% Local functions

function z = logit_poly(theta, s)
% Polynomial in s with coefficients theta, missing higher terms treated as 0
z = theta(1) + 0 * s;
if numel(theta) > 1
	z = z + theta(2) * s;
end
if numel(theta) > 2
	z = z + theta(3) * s.^2;
end
end

function H = numerical_hessian(f, x)
% Central finite-difference Hessian of a scalar function at x
n = numel(x);
h = 1e-3 * max(abs(x), 1);
H = zeros(n);
for i = 1:n
	for j = i:n
		ei = zeros(size(x)); ei(i) = h(i);
		ej = zeros(size(x)); ej(j) = h(j);
		H(i, j) = (f(x + ei + ej) - f(x + ei - ej) - f(x - ei + ej) + f(x - ei - ej)) / (4 * h(i) * h(j));
		H(j, i) = H(i, j);
	end
end
end
