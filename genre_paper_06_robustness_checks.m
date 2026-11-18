%% genre_paper_06_robustness_checks.m
% ========================================================================
%  GENRE PAPER PIPELINE — ROBUSTNESS CHECKS (reviewer comments, §4.1–4.2)
% ========================================================================
% Two checks prompted by reviewer comments on the statistical approach.
%
% CHECK 1 (variance decomposition, §4.1 / Fig 2). In the published
% decomposition, date enters as a single linear term while genre enters
% as dummies. A linear term can only capture steady drift, so any
% nonlinear temporal structure is missed by "date", and because the genre
% mix changes across periods, the genre dummies can absorb that missed
% signal. The share counted as unique to genre is then inflated. The fix
% is to let date enter as period dummies too, so both predictors are
% categorical. Run three variants:
%   (a) date linear              (replicates the published numbers)
%   (b) date as the four epochs  (the natural historical units)
%   (c) date binned into as many quantile bins as there are genres,
%       so the two predictors have comparable degrees of freedom
% If the genre share survives (b) and (c), the objection is answered.
%
% CHECK 2 (joint genre test, §4.2). The published instance-level p-values
% (around 1e-111 unclustered, 1e-156 clustered) sit so far in the tail
% that they only reflect the reference distribution, not the evidence,
% and the clustered one coming out SMALLER than the unclustered one is an
% artifact of comparing a chi-square tail with an F tail at absurd
% statistic values. This check recomputes the unclustered F with both
% degrees of freedom reported, and the clustered joint Wald test against
% both its chi-square reference and the more conservative F(q, G-1)
% reference, where G is the number of texts (clusters). Expect every
% version to land below any reportable threshold, which is how the paper
% now states it.
%
% Standalone on purpose: reads only the saved analysis set, writes no
% files, and prints everything to the console.
%
% Requires: genre_paper_analysis_set.mat (step 00)

clc;

%% ---- knobs -------------------------------------------------------------
% §4.1 diachronic set (same filters as genre_paper_04)
minSignsPerText  = 1;
minCountPerEpoch = 2;
selectedEpochs   = [ "Altes Reich"; "Mittleres Reich"; ...
                     "Neues Reich"; "Griechisch-römische Zeit" ];

% §4.2 New Kingdom set (same filters as the paper's genre-effect model)
anchorEpoch          = "Neues Reich";
minInstancesPerGenre = 100;
minTextsPerGenre     = 2;

%% ---- load --------------------------------------------------------------
load('genre_paper_analysis_set.mat', 'instances');

%% ======================================================================
%  CHECK 1  Variance decomposition with date as a categorical variable
%% ======================================================================
diachronicSet = instances(instances.has_genre & ...
                          instances.text_length > minSignsPerText, :);
diachronicSet = diachronicSet(ismember(diachronicSet.epoche, selectedEpochs), :);
keepMdc = local_mdc_with_min_count_per_epoch(diachronicSet, ...
    selectedEpochs, minCountPerEpoch);
diachronicSet = diachronicSet(ismember(diachronicSet.mdc, keepMdc), :);

fprintf('CHECK 1 set: %d instances, %d signs (expected 7698, 43)\n\n', ...
    height(diachronicSet), numel(unique(diachronicSet.mdc)));

% Within-sign complexity, as in the paper
[signGroup, ~] = findgroups(diachronicSet.mdc);
signMeans = splitapply(@mean, diachronicSet.complexity, signGroup);
centered  = diachronicSet.complexity - signMeans(signGroup);

genreCat = categorical(diachronicSet.genre);
nGenres  = numel(categories(genreCat));

% (a) date linear (the published variant)
local_decomposition('(a) date linear   ', centered, ...
    diachronicSet.date, genreCat, false);

% (b) date as the four epochs
local_decomposition('(b) date as epochs', centered, ...
    categorical(diachronicSet.epoche), genreCat, true);

% (c) date in quantile bins, one bin per genre level, so both
%     predictors spend a comparable number of degrees of freedom
binEdges = quantile(diachronicSet.date, (0:nGenres) / nGenres);
binEdges(1) = -inf; binEdges(end) = inf;
dateBins = discretize(diachronicSet.date, unique(binEdges));
local_decomposition('(c) date in bins  ', centered, ...
    categorical(dateBins), genreCat, true);

fprintf(['  Reading: if unique(genre) stays well ahead of unique(date)\n' ...
         '  in (b) and (c), the decomposition is not an artifact of\n' ...
         '  giving date only one linear term.\n\n']);

%% ======================================================================
%  CHECK 2  Joint genre test with honest reference distributions
%% ======================================================================
nkSet = instances(instances.has_genre & instances.epoche == anchorEpoch, :);

[genreGroupNK, genreNamesNK] = findgroups(nkSet.genre);
instPerGenre = splitapply(@numel, nkSet.complexity, genreGroupNK);
textsPerGenre = splitapply(@(t) numel(unique(t)), nkSet.text, genreGroupNK);
bigGenres = genreNamesNK(instPerGenre >= minInstancesPerGenre & ...
                         textsPerGenre >= minTextsPerGenre);
nkSet = nkSet(ismember(nkSet.genre, bigGenres), :);

fprintf('CHECK 2 set: %d instances, %d graphemes, %d texts, %d genres\n', ...
    height(nkSet), numel(unique(nkSet.mdc)), ...
    numel(unique(nkSet.text)), numel(unique(nkSet.genre)));
fprintf('  (expected: 15932, 376, 481, 19)\n\n');

% Design: intercept | sign dummies | genre dummies
[signDummies, ~]  = local_dummies(nkSet.mdc);
[genreDummies, ~] = local_dummies(nkSet.genre);
X = [ones(height(nkSet), 1), signDummies, genreDummies];
y = nkSet.complexity;

nObs = height(nkSet);
kAll = size(X, 2);
qGenre = size(genreDummies, 2);
genreCols = kAll - qGenre + 1 : kAll;

beta = X \ y;
residuals = y - X * beta;

% ---- unclustered F for the genre block, with both dfs ----
X0 = X(:, 1:kAll - qGenre);
res0 = y - X0 * (X0 \ y);
rssFull = sum(residuals.^2);
rssRed  = sum(res0.^2);
dfResid = nObs - kAll;
Fstat = ((rssRed - rssFull) / qGenre) / (rssFull / dfResid);
pF = fcdf(Fstat, qGenre, dfResid, 'upper');
fprintf('Unclustered block F: F(%d, %d) = %.1f, %s\n', ...
    qGenre, dfResid, Fstat, local_p_string(pF));

% ---- clustered joint Wald test (CR1 sandwich, built here) ----
[clusterIdx, ~] = findgroups(nkSet.text);
nClusters = max(clusterIdx);
XtXinv = inv(X' * X);
meat = zeros(kAll);
for iCluster = 1:nClusters
    inCluster = clusterIdx == iCluster;
    Xg = X(inCluster, :);
    ug = residuals(inCluster);
    sg = Xg' * ug;
    meat = meat + sg * sg';
end
cr1 = nClusters / (nClusters - 1) * (nObs - 1) / (nObs - kAll);
Vclustered = cr1 * XtXinv * meat * XtXinv;

bGenre = beta(genreCols);
Vgenre = Vclustered(genreCols, genreCols);
WaldStat = bGenre' * (Vgenre \ bGenre);

pChi2  = chi2cdf(WaldStat, qGenre, 'upper');
pFref  = fcdf(WaldStat / qGenre, qGenre, nClusters - 1, 'upper');
fprintf('Clustered joint Wald (%d texts): W = %.1f\n', nClusters, WaldStat);
fprintf('  chi-square(%d) reference:  %s\n', qGenre, local_p_string(pChi2));
fprintf('  F(%d, %d) reference:      %s   <- the conservative one\n', ...
    qGenre, nClusters - 1, local_p_string(pFref));
fprintf(['  Reading: at statistic values this large, chi-square and F\n' ...
         '  tails diverge by orders of magnitude, so the exponents are\n' ...
         '  not comparable. Both land below any reportable threshold,\n' ...
         '  which is all the paper should claim.\n\n']);

% ---- text-level test, the number that carries the evidential weight ----
[textGroup, ~] = findgroups(nkSet.text);
signMeansNK = splitapply(@mean, nkSet.complexity, findgroups(nkSet.mdc));
[signGroupNK, ~] = findgroups(nkSet.mdc);
centeredNK = nkSet.complexity - signMeansNK(signGroupNK);
textMeans  = splitapply(@mean, centeredNK, textGroup);
textGenre  = splitapply(@(g) g(1), nkSet.genre, textGroup);

textModel = fitlm(table(categorical(textGenre), textMeans, ...
    'VariableNames', {'genre', 'meanComplexity'}), 'meanComplexity ~ genre');
fprintf('Text-level test: n = %d, R^2 = %.3f, F(%d, %d) = %.2f, p = %.4f\n', ...
    height(textModel.Variables), textModel.Rsquared.Ordinary, ...
    textModel.NumCoefficients - 1, textModel.DFE, ...
    textModel.ModelFitVsNullModel.Fstat, textModel.ModelFitVsNullModel.Pvalue);
fprintf('  (expected: n = 481, R^2 = 0.087, F = 2.46, p = 0.0008)\n\nDone.\n');

%% ---- local functions ---------------------------------------------------
function local_decomposition(label, y, datePredictor, genreCat, dateIsCategorical)
% Commonality analysis: unique and shared R^2 shares of date and genre.
    tbl = table(y, genreCat, 'VariableNames', {'y', 'genre'});
    if dateIsCategorical
        tbl.d = datePredictor;
    else
        tbl.d = datePredictor;   % numeric column, fitlm treats it linearly
    end
    r2Date  = fitlm(tbl, 'y ~ d').Rsquared.Ordinary;
    r2Genre = fitlm(tbl, 'y ~ genre').Rsquared.Ordinary;
    r2Both  = fitlm(tbl, 'y ~ d + genre').Rsquared.Ordinary;
    fprintf('%s  unique(genre) = %.4f  unique(date) = %.4f  shared = %.4f\n', ...
        label, r2Both - r2Date, r2Both - r2Genre, r2Date + r2Genre - r2Both);
end

function [dummies, levels] = local_dummies(labels)
% Reference-coded dummy block: one column per level after the first.
    cats = categorical(labels);
    levels = categories(cats);
    full = dummyvar(cats);
    dummies = full(:, 2:end);
end

function s = local_p_string(p)
% Honest p reporting: exact to three significant figures down to 1e-15,
% "below reporting threshold" beyond that.
    if p < 1e-15
        s = 'p < 1e-15 (below any reportable threshold)';
    else
        s = sprintf('p = %.3g', p);
    end
end

function keepMdc = local_mdc_with_min_count_per_epoch(tbl, epochs, minCount)
% Graphemes attested at least minCount times in EACH of the given epochs.
    [signGroup, signNames] = findgroups(tbl.mdc);
    nPerEpoch = zeros(numel(signNames), numel(epochs));
    for iEpoch = 1:numel(epochs)
        inEpoch = tbl.epoche == epochs(iEpoch);
        nPerEpoch(:, iEpoch) = accumarray(signGroup(inEpoch), 1, ...
                                          [numel(signNames), 1]);
    end
    keepMdc = signNames(all(nPerEpoch >= minCount, 2));
end
