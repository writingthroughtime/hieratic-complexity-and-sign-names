%% Option 4: penalized-spline multinomial logistic regression over all graphemes
% One model for the whole inventory. At year t the share of grapheme g is
%
%   p_g(t) = exp(eta_g(t)) / sum_h exp(eta_h(t)),   eta_g(t) = sum_k beta_gk B_k(t)
%
% with a cubic B-spline basis B_k in time. Graphemes below minTotalCount are
% pooled into one "other" category, which is also the reference category
% (its coefficients are fixed at zero), so every share is estimated
% relative to the pooled rest and all shares sum to one at every year.
%
% Each text contributes a multinomial likelihood for its counts, with the
% share vector averaged over the text's date interval by Gauss-Legendre
% quadrature (the expectation under a uniform date prior on the interval).
% A second-difference penalty lambda * sum (beta_g,k+2 - 2 beta_g,k+1 + beta_g,k)^2
% controls smoothness (P-splines, Eilers and Marx 1996). lambda is chosen
% by K-fold cross-validation over texts, so smoothness is set by held-out
% predictive likelihood rather than by eye.
%
% The objective is the negative log likelihood per token plus the penalty,
% minimized by L-BFGS with an analytic gradient (lbfgs_minimize.m, no
% toolbox needed).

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
minTotalCount = 200;		% graphemes with fewer tokens are pooled into "other"
nBasis = 14;				% B-spline basis functions across the corpus time span
degree = 3;					% cubic
nNodes = 6;					% Gauss-Legendre nodes per date interval
lambdaGrid = 10.^(-7:1:-2);	% penalty weights tried in cross-validation (per-token scale)
nFolds = 5;					% cross-validation folds over texts
maxIter = 400;				% L-BFGS iteration cap per fit
tCenter = -1200;			% year subtracted before scaling time to millennia
gridStep = 5;				% years between plotted points
nHighlight = 12;			% curves per highlight figure

epochNames = ["OK" "FIP" "MK" "SIP" "NK" "TIP" "LP" "GR"];
epochStarts = [-2686 -2160 -2055 -1650 -1550 -1069 -664 -332];


%% Load data and pool rare graphemes into "other"

tla = load_tla_text_counts(jsonFile);
[C, N, a, b, mdc, textID, textMid] = build_text_sign_matrix(tla);

nTexts = numel(N);
totalCount = full(sum(C, 1))';
included = totalCount >= minTotalCount;

mdcFit = [mdc(included); "other"];
Cfit = [full(C(:, included)), N - full(sum(C(:, included), 2))];	% nTexts x (G+1)
G = sum(included);
Ntot = sum(N);

bits = -log2(sum(Cfit, 1)' / Ntot);

fprintf('%i graphemes modeled, %i pooled into other (%.1f%% of tokens)\n', ...
	G, sum(~included), 100 * sum(Cfit(:, end)) / Ntot);


%% Quadrature nodes and basis

[tq, wq] = interval_quadrature(a, b, nNodes);
sq = (tq - tCenter) / 1000;
sRange = [min(sq(:)) max(sq(:))];

Bq = bspline_basis(sq(:), nBasis, degree, sRange);	% (nTexts*nNodes) x nBasis, column-major over texts then nodes
rowText = repmat((1:nTexts)', nNodes, 1);			% text index of each node row
wNode = wq(:);

t = (min(a):gridStep:max(b));
s = (t - tCenter) / 1000;
Bt = bspline_basis(s, nBasis, degree, sRange);

% Second-difference penalty matrix
D = diff(eye(nBasis), 2);
DtD = D' * D;

% Raw sum-of-rectangles share on the grid, as a backdrop
width = b - a + 1;
K = double(t >= a & t <= b) ./ width;
rawShare = (Cfit' * K) ./ (N' * K);


%% Objective and gradient
% beta is G x nBasis (the "other" row is fixed at zero). The parameter
% vector handed to the optimizer is beta(:).

objective = @(betaVec, lambda, textMask) pspline_objective(betaVec, lambda, textMask, ...
	Cfit, Bq, rowText, wNode, nTexts, nNodes, G, nBasis, DtD);


%% Cross-validation over texts to choose lambda

rng(1);
fold = mod(randperm(nTexts), nFolds)' + 1;		% column, one fold label per text
cvLogLik = zeros(numel(lambdaGrid), nFolds);	% held-out log likelihood per token

beta0 = zeros(G * nBasis, 1);
betaWarm = repmat({beta0}, nFolds, 1);			% each fold warm-starts from its previous lambda
for il = 1:numel(lambdaGrid)
	lambda = lambdaGrid(il);
	for k = 1:nFolds
		trainMask = fold ~= k;
		testMask = fold == k;
		betaFit = lbfgs_minimize(@(bv) objective(bv, lambda, trainMask), betaWarm{k}, maxIter, 1e-8, 10, false);
		betaWarm{k} = betaFit;
		[~, ~, llTest] = pspline_objective(betaFit, 0, testMask, Cfit, Bq, rowText, wNode, nTexts, nNodes, G, nBasis, DtD);
		cvLogLik(il, k) = llTest / sum(N(testMask));
	end
	fprintf('lambda = %.1e   held-out log lik per token = %.5f\n', lambda, mean(cvLogLik(il, :)));
end

[~, ilBest] = max(mean(cvLogLik, 2));
lambdaBest = lambdaGrid(ilBest);
fprintf('Chosen lambda = %.1e\n', lambdaBest);

figure(1); clf;
errorbar(log10(lambdaGrid), mean(cvLogLik, 2)', std(cvLogLik, 0, 2)' / sqrt(nFolds), '-o');
xlabel('log10 lambda');
ylabel('Held-out log likelihood per token');
title('Cross-validation over texts');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, '04 Cross-validation.svg'), 'ContentType', 'vector');
end


%% Final fit on all texts

[betaVec, fFinal, history] = lbfgs_minimize(@(bv) objective(bv, lambdaBest, true(nTexts, 1)), betaWarm{1}, 2 * maxIter, 1e-9, 10, true);
beta = reshape(betaVec, G, nBasis);

etaGrid = [Bt * beta', zeros(numel(t), 1)];			% nGrid x (G+1)
etaGrid = etaGrid - max(etaGrid, [], 2);
fittedShare = exp(etaGrid) ./ sum(exp(etaGrid), 2);
fittedShare = fittedShare';								% (G+1) x nGrid

figure(2); clf;
plot(history, '-');
xlabel('Iteration');
ylabel('Objective');
title('L-BFGS convergence, final fit');
grid on


%% Per-grapheme summary from the fitted curves

[peakShare, iPeak] = max(fittedShare, [], 2);
[troughShare, iTrough] = min(fittedShare, [], 2);
shareStart = fittedShare(:, 1);
shareEnd = fittedShare(:, end);
foldChange = log2(shareEnd ./ shareStart);				% doublings from corpus start to end
spanLog2 = log2(peakShare ./ troughShare);				% doublings between fitted max and min

summary = table(mdcFit, sum(Cfit, 1)', bits, shareStart, shareEnd, foldChange, ...
	t(iPeak)', peakShare, t(iTrough)', troughShare, spanLog2, ...
	'VariableNames', {'mdc' 'totalCount' 'bits' 'shareStart' 'shareEnd' 'log2EndOverStart' ...
	'peakYear' 'peakShare' 'troughYear' 'troughShare' 'log2PeakOverTrough'});
summary = sortrows(summary, 'log2EndOverStart', 'descend');

writetable(summary, fullfile(scriptDir, 'rise_and_fall_04_pspline_summary.csv'), 'Encoding', 'UTF-8');

curves = array2table(fittedShare, 'VariableNames', "year_" + replace(string(t), "-", "m"));
curves = [table(mdcFit, 'VariableNames', {'mdc'}), curves];
writetable(curves, fullfile(scriptDir, 'rise_and_fall_04_pspline_curves.csv'), 'Encoding', 'UTF-8');
disp('Saved rise_and_fall_04_pspline_summary.csv and rise_and_fall_04_pspline_curves.csv');


%% Colors

rng(1);
lineColor = hsv(G + 1);
lineColor = lineColor(randperm(G + 1), :) * 0.85;


%% All fitted share curves, linear axis

figure(3); clf;
hold on
for i = 1:G
	plot(t, fittedShare(i, :), 'Color', lineColor(i, :), 'LineWidth', 0.75);
	text(t(iPeak(i)), peakShare(i), mdcFit(i), 'FontSize', 6, ...
		'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom');
end
hold off
xlabel('Year');
ylabel('Share of all sign tokens');
title(sprintf('P-spline multinomial fit, lambda = %.0e, %i basis functions', lambdaBest, nBasis));
xline(epochStarts, ':', epochNames, 'LabelOrientation', 'horizontal');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, '04 All fitted curves.svg'), 'ContentType', 'vector');
end


%% All fitted share curves, log axis
% The multinomial fit never produces exact zeros, so a floor is only
% needed for readability.

figure(4); clf;
hold on
for i = 1:G
	plot(t, fittedShare(i, :), 'Color', lineColor(i, :), 'LineWidth', 0.75);
	text(t(iPeak(i)), peakShare(i), mdcFit(i), 'FontSize', 6, ...
		'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom');
end
hold off
set(gca, 'YScale', 'log');
ylim([1e-5 0.1]);
xlabel('Year');
ylabel('Share of all sign tokens');
title('P-spline multinomial fit, log axis');
xline(epochStarts, ':', epochNames, 'LabelOrientation', 'horizontal');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, '04 All fitted curves log.svg'), 'ContentType', 'vector');
end


%% Highlight figures: fitted curve over the raw rectangle share

highlights = {
	'Largest rise, start to end',		sortrows(summary(summary.mdc ~= "other", :), 'log2EndOverStart', 'descend')
	'Largest fall, start to end',		sortrows(summary(summary.mdc ~= "other", :), 'log2EndOverStart', 'ascend')
	'Largest peak-to-trough range',		sortrows(summary(summary.mdc ~= "other", :), 'log2PeakOverTrough', 'descend')
	'Smallest peak-to-trough range',	sortrows(summary(summary.mdc ~= "other", :), 'log2PeakOverTrough', 'ascend')
};

for h = 1:size(highlights, 1)
	sel = highlights{h, 2};
	sel = sel(1:min(nHighlight, height(sel)), :);

	figure(10 + h); clf;
	hold on
	for r = 1:height(sel)
		i = find(mdcFit == sel.mdc(r));
		plot(t, rawShare(i, :), '-', 'Color', 0.4 * lineColor(i, :) + 0.6, 'LineWidth', 0.5);
		plot(t, fittedShare(i, :), '-', 'Color', lineColor(i, :), 'LineWidth', 1.5);
		text(t(iPeak(i)), peakShare(i), mdcFit(i), 'FontSize', 8, ...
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
		exportgraphics(gcf, fullfile(figureDir, ['04 ' highlights{h, 1} '.svg']), 'ContentType', 'vector');
	end
end


%% Local functions

function [f, g, ll] = pspline_objective(betaVec, lambda, textMask, Cfit, Bq, rowText, wNode, nTexts, nNodes, G, nBasis, DtD)
% Negative penalized log likelihood per token and its gradient.
% textMask selects the texts that contribute (logical nTexts x 1).
% ll is the unpenalized log likelihood summed over the selected texts.

beta = reshape(betaVec, G, nBasis);

% Linear predictor and share at every quadrature node, reference column last
eta = [Bq * beta', zeros(size(Bq, 1), 1)];
eta = eta - max(eta, [], 2);
P = exp(eta);
P = P ./ sum(P, 2);												% (nTexts*nNodes) x (G+1)

% Interval-averaged share per text
pbar = zeros(nTexts, G + 1);
for q = 1:nNodes
	rows = (q - 1) * nTexts + (1:nTexts);
	pbar = pbar + wNode(rows) .* P(rows, :);
end
pbar = max(pbar, 1e-300);

Cm = Cfit .* textMask;											% zero out texts not in the mask
nTok = sum(Cm(:));
ll = sum(sum(Cm .* log(pbar)));

% Gradient with respect to eta at each node, then chain through the basis
R = Cm ./ pbar;													% nTexts x (G+1)
Rq = R(rowText, :);
S = P .* Rq;
Geta = wNode .* (S - P .* sum(S, 2));							% d ll / d eta, node rows
Gbeta = (Bq' * Geta(:, 1:G))';									% G x nBasis

pen = lambda * sum(sum((beta * DtD) .* beta));
f = -ll / nTok + pen;
g = -Gbeta(:) / nTok + 2 * lambda * reshape(beta * DtD, [], 1);

end
