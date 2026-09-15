%% Option 5: Bayesian hierarchical model with latent text dates
% Each text j has an unknown true date t_j with a uniform prior on its
% interval [a_j, b_j]. Given the date, the text's sign counts are
% multinomial with shares
%
%   p_g(t) = exp(eta_g(t)) / (1 + sum_h exp(eta_h(t)))
%   eta_g(t) = alpha_g + beta_g s + gamma_g s^2,   s = (t - tCenter) / 1000
%
% for the modeled graphemes g, and the pooled "other" category as the
% reference with eta = 0. The quadratic allows rise, fall, rise-then-fall
% and fall-then-rise. Slopes and curvatures are drawn from population
% distributions, beta_g ~ N(mu_beta, sigma_beta^2) and gamma_g ~
% N(mu_gamma, sigma_gamma^2), so rare graphemes borrow strength from the
% rest and the population parameters describe the inventory as a whole.
%
% Inference is Metropolis-within-Gibbs, written out here so that nothing
% beyond base MATLAB is needed:
%   - grapheme blocks (alpha, beta, gamma) by random-walk Metropolis, with
%     the multinomial denominator updated incrementally so each block costs
%     O(nTexts)
%   - latent dates by an independence proposal from the uniform prior,
%     vectorized over all texts
%   - population means and variances by Gibbs steps under a flat prior on
%     (mu, log sigma)
% Step sizes adapt during burn-in.
%
% The latent dates are shared by all graphemes, so a text's date is
% informed by its whole sign composition. This is the same information a
% palaeographer uses, and it is also partly circular for a study of sign
% frequency. Set updateDates = false to hold every text at its interval
% midpoint and compare.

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
minTotalCount = 200;	% graphemes with fewer tokens are pooled into "other"
tCenter = -1200;		% year subtracted before scaling time to millennia
nIter = 6000;			% MCMC iterations
nBurn = 3000;			% discarded
thin = 10;				% keep every thin-th iteration after burn-in
updateDates = true;		% sample latent dates (false: fix at interval midpoints)
alphaPriorSD = 5;		% prior SD on alpha_g (intercepts)
gridStep = 25;			% years between grid points for posterior curves
nHighlight = 12;		% curves per highlight figure
rngSeed = 1;

epochNames = ["OK" "FIP" "MK" "SIP" "NK" "TIP" "LP" "GR"];
epochStarts = [-2686 -2160 -2055 -1650 -1550 -1069 -664 -332];


%% Load data and pool rare graphemes

tla = load_tla_text_counts(jsonFile);
[C, N, a, b, mdc, textID, textMid] = build_text_sign_matrix(tla);

nTexts = numel(N);
totalCount = full(sum(C, 1))';
included = totalCount >= minTotalCount;

mdcFit = mdc(included);
Cfit = full(C(:, included));							% nTexts x G, "other" is N - sum
G = sum(included);
bits = -log2(sum(Cfit, 1)' / sum(N));

fprintf('%i graphemes modeled, %i pooled into other\n', G, sum(~included));

sA = (a - tCenter) / 1000;
sB = (b - tCenter) / 1000;
sWidth = sB - sA;


%% Initial state
% Intercepts from overall shares, slopes and curvatures at zero, dates at
% interval midpoints.

rng(rngSeed);

pOverall = sum(Cfit, 1)' / sum(N);
pOther = 1 - sum(pOverall);
alpha = log(pOverall / pOther);
beta = zeros(G, 1);
gamma = zeros(G, 1);
muBeta = 0; sigBeta = 1;
muGamma = 0; sigGamma = 1;

if updateDates
	sDate = sA + sWidth .* rand(nTexts, 1);
else
	sDate = (sA + sB) / 2;
end

etaOf = @(al, be, ga, sd) al' + be' .* sd + ga' .* sd.^2;	% nTexts x G
Eta = etaOf(alpha, beta, gamma, sDate);
ExpEta = exp(Eta);
Denom = 1 + sum(ExpEta, 2);

% Log likelihood contribution per text, up to constants
textLogLik = @(Eta, Denom) sum(Cfit .* Eta, 2) - N .* log(Denom);

step = repmat([0.2 0.2 0.2], G, 1);						% random-walk SDs per grapheme block
accepted = zeros(G, 1);
acceptedDates = 0;
lastReset = 0;											% iteration at which the acceptance counters were last zeroed

nKeep = floor((nIter - nBurn) / thin);
keepAlpha = zeros(G, nKeep);
keepBeta = zeros(G, nKeep);
keepGamma = zeros(G, nKeep);
keepDate = zeros(nTexts, nKeep);
keepHyper = zeros(4, nKeep);
kept = 0;


%% MCMC

tic
for it = 1:nIter

	% Grapheme blocks
	for g = 1:G
		prop = [alpha(g) beta(g) gamma(g)] + step(g, :) .* randn(1, 3);
		etaNew = prop(1) + prop(2) * sDate + prop(3) * sDate.^2;
		expNew = exp(etaNew);
		denomNew = Denom - ExpEta(:, g) + expNew;

		dLogLik = sum(Cfit(:, g) .* (etaNew - Eta(:, g))) - sum(N .* (log(denomNew) - log(Denom)));
		dLogPrior = -0.5 * ((prop(1)^2 - alpha(g)^2) / alphaPriorSD^2 ...
			+ ((prop(2) - muBeta)^2 - (beta(g) - muBeta)^2) / sigBeta^2 ...
			+ ((prop(3) - muGamma)^2 - (gamma(g) - muGamma)^2) / sigGamma^2);

		if log(rand) < dLogLik + dLogPrior
			alpha(g) = prop(1); beta(g) = prop(2); gamma(g) = prop(3);
			Eta(:, g) = etaNew;
			ExpEta(:, g) = expNew;
			Denom = denomNew;
			accepted(g) = accepted(g) + 1;
		end
	end

	% Latent dates: independence proposal from the uniform prior, all texts at once
	if updateDates
		sProp = sA + sWidth .* rand(nTexts, 1);
		EtaProp = etaOf(alpha, beta, gamma, sProp);
		ExpProp = exp(EtaProp);
		DenomProp = 1 + sum(ExpProp, 2);
		dLL = textLogLik(EtaProp, DenomProp) - textLogLik(Eta, Denom);
		take = log(rand(nTexts, 1)) < dLL;
		sDate(take) = sProp(take);
		Eta(take, :) = EtaProp(take, :);
		ExpEta(take, :) = ExpProp(take, :);
		Denom(take) = DenomProp(take);
		acceptedDates = acceptedDates + sum(take);
	end

	% Population parameters, Gibbs under p(mu, sigma^2) proportional to 1 / sigma^2
	muBeta = mean(beta) + sigBeta / sqrt(G) * randn;
	sigBeta = sqrt(sum((beta - muBeta).^2) / sum(randn(G, 1).^2));
	muGamma = mean(gamma) + sigGamma / sqrt(G) * randn;
	sigGamma = sqrt(sum((gamma - muGamma).^2) / sum(randn(G, 1).^2));

	if mod(it, 500) == 0
		fprintf('iter %5i / %i   %.0f s   mean block acceptance %.2f   date acceptance %.2f\n', ...
			it, nIter, toc, mean(accepted) / max(it - lastReset, 1), acceptedDates / (nTexts * it));
	end

	% Adapt step sizes during burn-in
	if it <= nBurn && mod(it, 100) == 0
		rate = accepted / (it - lastReset);
		step(rate < 0.2, :) = step(rate < 0.2, :) * 0.7;
		step(rate > 0.4, :) = step(rate > 0.4, :) * 1.4;
		accepted(:) = 0;
		lastReset = it;
	end

	% Store
	if it > nBurn && mod(it - nBurn, thin) == 0
		kept = kept + 1;
		keepAlpha(:, kept) = alpha;
		keepBeta(:, kept) = beta;
		keepGamma(:, kept) = gamma;
		keepDate(:, kept) = tCenter + 1000 * sDate;
		keepHyper(:, kept) = [muBeta; sigBeta; muGamma; sigGamma];
	end

end


%% Posterior share curves on a year grid

t = (min(a):gridStep:max(b));
s = (t - tCenter) / 1000;
nGrid = numel(t);

shareSamples = zeros(G + 1, nGrid, nKeep);
for k = 1:nKeep
	E = [keepAlpha(:, k) + keepBeta(:, k) * s + keepGamma(:, k) * s.^2; zeros(1, nGrid)];
	E = E - max(E, [], 1);
	P = exp(E);
	shareSamples(:, :, k) = P ./ sum(P, 1);
end

shareMean = mean(shareSamples, 3);
shareLo = quantile(shareSamples, 0.025, 3);
shareHi = quantile(shareSamples, 0.975, 3);


%% Per-grapheme posterior summary

betaMean = mean(keepBeta, 2);
betaLo = quantile(keepBeta, 0.025, 2);
betaHi = quantile(keepBeta, 0.975, 2);
pRise = mean(keepBeta > 0, 2);
gammaMean = mean(keepGamma, 2);
pPeaked = mean(keepGamma < 0, 2);

% Year of the fitted extremum per sample, reported where it lies inside the corpus
extremum = tCenter + 1000 * (-keepBeta ./ (2 * keepGamma));
extremum(extremum < min(a) | extremum > max(b)) = NaN;
extremumMedian = median(extremum, 2, 'omitnan');
pExtremumInside = mean(~isnan(extremum), 2);

class = repmat("unclear", G, 1);
class(pRise > 0.975) = "rise";
class(pRise < 0.025) = "fall";
class(pPeaked > 0.975 & pExtremumInside > 0.9) = "rise-fall";
class(pPeaked < 0.025 & pExtremumInside > 0.9) = "fall-rise";

[peakShare, iPeak] = max(shareMean(1:G, :), [], 2);

summary = table(mdcFit, sum(Cfit, 1)', bits, class, betaMean / log(2), betaLo / log(2), betaHi / log(2), ...
	pRise, gammaMean, pPeaked, extremumMedian, pExtremumInside, t(iPeak)', peakShare, ...
	'VariableNames', {'mdc' 'totalCount' 'bits' 'class' 'slopeDoublingsPerMillennium' 'slopeLo' 'slopeHi' ...
	'pRise' 'curvature' 'pPeaked' 'extremumYear' 'pExtremumInside' 'peakYear' 'peakShare'});
summary = sortrows(summary, 'slopeDoublingsPerMillennium', 'descend');

writetable(summary, fullfile(scriptDir, 'rise_and_fall_05_bayesian_summary.csv'), 'Encoding', 'UTF-8');
disp('Saved rise_and_fall_05_bayesian_summary.csv');

fprintf('\nClass counts:\n');
disp(groupcounts(summary.class));
fprintf('Population slope: mean %.3f, SD %.3f log2 odds per millennium\n', ...
	mean(keepHyper(1, :)) / log(2), mean(keepHyper(2, :)) / log(2));


%% Traces of the population parameters

figure(1); clf;
plot(keepHyper', '-');
legend({'\mu_\beta' '\sigma_\beta' '\mu_\gamma' '\sigma_\gamma'}, 'Location', 'best');
xlabel('Kept sample');
ylabel('Value');
title('Population parameter traces (after burn-in, thinned)');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, '05 Hyperparameter traces.svg'), 'ContentType', 'vector');
end


%% Colors

rng(1);
lineColor = hsv(G);
lineColor = lineColor(randperm(G), :) * 0.85;


%% Highlight figures: posterior mean with 95% band

highlights = {
	'Highest posterior probability of rise',	sortrows(summary, 'pRise', 'descend')
	'Highest posterior probability of fall',	sortrows(summary, 'pRise', 'ascend')
	'Rise then fall',							sortrows(summary(summary.class == "rise-fall", :), 'peakShare', 'descend')
	'Widest 95% slope interval',				sortrows([summary table(summary.slopeHi - summary.slopeLo, 'VariableNames', {'w'})], 'w', 'descend')
};

for h = 1:size(highlights, 1)
	sel = highlights{h, 2};
	sel = sel(1:min(nHighlight, height(sel)), :);
	if isempty(sel)
		continue
	end

	figure(10 + h); clf;
	hold on
	for r = 1:height(sel)
		i = find(mdcFit == sel.mdc(r));
		fill([t fliplr(t)], [shareLo(i, :) fliplr(shareHi(i, :))], lineColor(i, :), ...
			'FaceAlpha', 0.15, 'EdgeColor', 'none');
		plot(t, shareMean(i, :), '-', 'Color', lineColor(i, :), 'LineWidth', 1.5);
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
		exportgraphics(gcf, fullfile(figureDir, ['05 ' highlights{h, 1} '.svg']), 'ContentType', 'vector');
	end
end


%% Posterior slope against information content

figure(20); clf;
errorbar(summary.bits, summary.slopeDoublingsPerMillennium, ...
	summary.slopeDoublingsPerMillennium - summary.slopeLo, summary.slopeHi - summary.slopeDoublingsPerMillennium, ...
	'.', 'CapSize', 0);
hold on
yline(0, '-');
hold off
xlabel('Information content (bits)');
ylabel('Slope, log2 odds per millennium (95% interval)');
title('Posterior slope per grapheme');
grid on

if saveFigures
	set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
	exportgraphics(gcf, fullfile(figureDir, '05 Slope vs information.svg'), 'ContentType', 'vector');
end


%% Where the model moved the text dates
% Posterior mean date minus the interval midpoint, against interval width.
% Large shifts mean the sign composition pulled the text toward one end of
% its interval. This is the circular part of the model made visible.

if updateDates
	dateShift = mean(keepDate, 2) - textMid;
	figure(21); clf;
	scatter(b - a, dateShift, 10, 'filled', 'MarkerFaceAlpha', 0.5);
	hold on
	yline(0, '-');
	hold off
	xlabel('Date interval width (years)');
	ylabel('Posterior mean date minus interval midpoint (years)');
	title('Shift of text dates under the model');
	grid on

	if saveFigures
		set(gcf, 'Units', 'centimeters', 'Position', figurePosition);
		exportgraphics(gcf, fullfile(figureDir, '05 Date shifts.svg'), 'ContentType', 'vector');
	end
end
