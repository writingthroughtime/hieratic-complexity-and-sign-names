%% layout_01_metric_calibration.m
% ========================================================================
%  QUADRATIC HIERATIC PIPELINE - LAYOUT STEP 1:  calibrate the L metrics
% ========================================================================
% Runs all four candidate definitions of L against the synthetic pages and
% reports whether they agree, whether each separates quadrat layout from
% running-line layout, and whether the periodicity metric recovers the
% true quadrat side.
%
% This is the calibration the brief requires before any hieratic value is
% believed, done against synthetic material now and to be repeated against
% real hieroglyphic plates when they arrive. The brief's argument is that
% a metric which fails to score hieroglyphic writing high is wrong rather
% than the history being surprising, and the same logic applies here with
% the advantage that the true s is known.
%
% THE FOUR METRICS, in the brief's order of implementation cost:
%   1 periodicity of the ink profile   no segmentation needed, built first
%   2 gap bimodality                   robustness check
%   3 position modulo s                robustness check
%   4 vertical co-occurrence           most interpretable, built second
%
% Report a composite only if the components agree. This script produces
% the agreement evidence rather than assuming it.
%
% Requires: layout_synthetic_pages.mat   (step 00)
%           ink_profile.m, profile_periodicity.m, vertical_cooccurrence.m,
%           gap_bimodality.m, boundary_phase_concentration.m
% Writes:   quadratic/layout/layout_calibration.mat
%           quadratic/layout/layout_calibration.csv

clc; close all;
set(groot, 'defaultAxesFontName', 'Times New Roman');

%% ---- paths -------------------------------------------------------------
layoutRoot = fileparts(mfilename('fullpath'));
quadRoot   = fileparts(layoutRoot);
repoRoot   = fileparts(quadRoot);
addpath(quadRoot, fullfile(quadRoot,'signs'), layoutRoot);

syntheticPagesFile = fullfile(layoutRoot, 'layout_synthetic_pages.mat');
calibrationFile    = fullfile(layoutRoot, 'layout_calibration.mat');
calibrationCsvFile = fullfile(layoutRoot, 'layout_calibration.csv');

%% ---- knobs -------------------------------------------------------------
profileSmoothing = 3;       % moving average on the ink profile, pixels
baselineBand     = 0.5;     % baseline band around s, as a fraction of s
cooccurrenceOverlap = 0.5;
minInkFraction   = 0.005;

% Period sweep for the recovery check. The metric is given s rather than
% searching for it, so recovery is tested by scoring a range of candidate
% values and confirming the true one wins.
periodSweepFactors = 0.4:0.02:2.0;

saveFigures    = true;
figureFolder   = fullfile(repoRoot, 'figures', 'quadratic');
figurePosition = [1 1 20 12]*2;

typeColors = [ ...
    0.25 0.50 0.35;   % strict_quadrat, the positive control
    0.80 0.35 0.36;   % running_line, the negative control
    0.65 0.50 0.25;   % loose_quadrat, the intermediate case
    0.35 0.45 0.60];  % columns, the vertical writing axis

%% ---- load --------------------------------------------------------------
load(syntheticPagesFile, 'pages', 'quadratSide', 'pageTypes');
fprintf('Loaded %d synthetic pages, true s = %d px\n', numel(pages), quadratSide);

%% ---- score every page with every metric --------------------------------
calibration = table;
calibration.type            = pageTypes(:);
calibration.writing_axis    = strings(numel(pages),1);
calibration.true_s          = repmat(quadratSide, numel(pages), 1);
calibration.periodicity     = nan(numel(pages),1);
calibration.spectral_peak   = nan(numel(pages),1);
calibration.cooccurrence    = nan(numel(pages),1);
calibration.gap_bimodality  = nan(numel(pages),1);
calibration.gap_ratio       = nan(numel(pages),1);
calibration.phase_concentration = nan(numel(pages),1);
calibration.rayleigh_p      = nan(numel(pages),1);

profilesByType = cell(numel(pages),1);
periodicityDetails = cell(numel(pages),1);

for iPage = 1:numel(pages)

    pageImage = pages(iPage).image;
    writingAxis = pages(iPage).writing_axis;
    calibration.writing_axis(iPage) = writingAxis;

    % Metric 1, periodicity of the ink profile.
    [profile, axisCoordinate] = ink_profile(pageImage, writingAxis, ...
        'Smooth', profileSmoothing);
    profilesByType{iPage} = struct('profile', profile, 'coordinate', axisCoordinate);

    [peakPower, periodicityResult] = profile_periodicity(profile, quadratSide, ...
        'Method', 'autocorrelation', 'BaselineBand', baselineBand);
    calibration.periodicity(iPage) = peakPower;
    periodicityDetails{iPage} = periodicityResult;

    calibration.spectral_peak(iPage) = profile_periodicity(profile, quadratSide, ...
        'Method', 'spectrum', 'BaselineBand', baselineBand);

    % Metric 4, vertical co-occurrence. Defined for the horizontal axis as
    % written. For column pages the image is transposed so that the
    % writing axis runs along the first dimension the function scans.
    if writingAxis == "vertical"
        cooccurrenceImage = pageImage';
    else
        cooccurrenceImage = pageImage;
    end
    calibration.cooccurrence(iPage) = vertical_cooccurrence(cooccurrenceImage, ...
        quadratSide, 'Overlap', cooccurrenceOverlap, 'MinInk', minInkFraction);

    % Metric 2, gap bimodality. Gaps are taken between runs of ink in the
    % profile, which stands in for the sign group segmentation that the
    % real pipeline will get from the autofacsimile tool.
    inkPresent = profile > (0.1 * max(profile));
    runStarts = find(diff([false; inkPresent]) == 1);
    runEnds   = find(diff([inkPresent; false]) == -1);
    if numel(runStarts) > 2
        gapSizes = runStarts(2:end) - runEnds(1:end-1);
        [bimodality, gapResult] = gap_bimodality(gapSizes);
        calibration.gap_bimodality(iPage) = bimodality;
        if isfield(gapResult, 'gap_ratio')
            calibration.gap_ratio(iPage) = gapResult.gap_ratio;
        end
    end

    % Metric 3, position modulo s.
    [concentration, phaseResult] = boundary_phase_concentration(runStarts, quadratSide);
    calibration.phase_concentration(iPage) = concentration;
    calibration.rayleigh_p(iPage) = phaseResult.rayleigh_p;

    fprintf('\n%-16s  periodicity %6.2f  co-occurrence %5.3f  phase R %5.3f  p %.3g\n', ...
        pages(iPage).type, calibration.periodicity(iPage), ...
        calibration.cooccurrence(iPage), concentration, phaseResult.rayleigh_p);
end

disp(' ');
disp('L metric calibration on synthetic pages:');
disp(calibration);
writetable(calibration, calibrationCsvFile);
fprintf('Wrote %s\n', calibrationCsvFile);

%% ---- does the periodicity metric recover the true s? -------------------
% The metric takes s as given, so recovery is checked by scoring a range
% of candidate periods and confirming the true one is the winner. A page
% whose best candidate sits far from the truth means the profile carries
% periodicity at a different scale, which on a real plate would point at
% line spacing having been measured wrong.
candidatePeriods = periodSweepFactors * quadratSide;
recoveryCurves = nan(numel(candidatePeriods), numel(pages));

for iPage = 1:numel(pages)
    profile = profilesByType{iPage}.profile;
    for iCandidate = 1:numel(candidatePeriods)
        recoveryCurves(iCandidate, iPage) = profile_periodicity(profile, ...
            candidatePeriods(iCandidate), 'Method', 'autocorrelation', ...
            'BaselineBand', baselineBand);
    end
end

fprintf('\nPeriod recovery, best candidate against true s = %d px:\n', quadratSide);
for iPage = 1:numel(pages)
    [~, bestCandidate] = max(recoveryCurves(:, iPage));
    fprintf('  %-16s best at %5.1f px  (%.0f%% of true s)\n', pages(iPage).type, ...
        candidatePeriods(bestCandidate), 100*candidatePeriods(bestCandidate)/quadratSide);
end

%% ---- do the metrics agree? ---------------------------------------------
% The brief allows a composite only if the components agree. Agreement is
% measured here as the rank correlation across pages between each pair of
% metrics. Four pages is too few for a meaningful coefficient, so the
% ordering is reported instead and the correlation is computed only as a
% placeholder for the real series.
metricNames = ["periodicity","cooccurrence","gap_bimodality","phase_concentration"];
metricMatrix = [calibration.periodicity, calibration.cooccurrence, ...
                calibration.gap_bimodality, calibration.phase_concentration];

fprintf('\nRanking of pages by each metric, highest first:\n');
for iMetric = 1:numel(metricNames)
    [~, rankOrder] = sort(metricMatrix(:, iMetric), 'descend', 'MissingPlacement', 'last');
    fprintf('  %-20s %s\n', metricNames(iMetric), ...
        strjoin(cellstr(calibration.type(rankOrder))', ' > '));
end

strictRow  = find(calibration.type == "strict_quadrat");
runningRow = find(calibration.type == "running_line");
fprintf('\nSeparation, strict quadrat against running line:\n');
for iMetric = 1:numel(metricNames)
    fprintf('  %-20s %8.3f vs %8.3f\n', metricNames(iMetric), ...
        metricMatrix(strictRow, iMetric), metricMatrix(runningRow, iMetric));
end

save(calibrationFile, 'calibration', 'recoveryCurves', 'candidatePeriods', ...
     'metricNames', 'metricMatrix');
fprintf('\nSaved %s\n', calibrationFile);

%% ---- figures -----------------------------------------------------------
if saveFigures && ~exist(figureFolder, 'dir'); mkdir(figureFolder); end

%% ======================================================================
%  FIG 71  Ink profiles
% ======================================================================
% The one-dimensional signal every periodicity claim rests on. A strict
% quadrat page should show an obvious repeat at s, a running-line page
% should not.
figure(71); clf;
set(gcf, 'Name', 'Fig 71: Ink profiles', ...
         'Units', 'centimeters', 'Position', figurePosition);

for iPage = 1:numel(pages)
    profile = profilesByType{iPage}.profile;
    plot(profilesByType{iPage}.coordinate, profile / max(profile), '-', ...
        'LineWidth', 1.3, 'Color', typeColors(iPage,:), ...
        'DisplayName', replace(pages(iPage).type, '_', ' '));
    hold on;
end
for iMultiple = 1:10
    xline(iMultiple * quadratSide, 'k:', 'HandleVisibility', 'off');
end
xlim([0 10*quadratSide]);
xlabel('position along writing axis (px)'); ylabel('normalized ink density');
legend('Location', 'northeast');
title('Ink profiles, with multiples of the true quadrat side marked');
grid on; box off; hold off;

%% ======================================================================
%  FIG 72  Autocorrelation
% ======================================================================
figure(72); clf;
set(gcf, 'Name', 'Fig 72: Profile autocorrelation', ...
         'Units', 'centimeters', 'Position', figurePosition);

for iPage = 1:numel(pages)
    plot(periodicityDetails{iPage}.lags, periodicityDetails{iPage}.autocorrelation, ...
        '-', 'LineWidth', 1.5, 'Color', typeColors(iPage,:), ...
        'DisplayName', replace(pages(iPage).type, '_', ' '));
    hold on;
end
xline(quadratSide, 'k--', 'true s', 'LineWidth', 1.4, 'HandleVisibility', 'off');
xlim([0 5*quadratSide]);
xlabel('lag (px)'); ylabel('autocorrelation');
legend('Location', 'northeast');
title('Autocorrelation of the ink profile');
grid on; box off; hold off;

%% ======================================================================
%  FIG 73  Period recovery
% ======================================================================
% Peak power as a function of the candidate period. A maximum at the
% dashed line means the metric would have found s on its own, which is
% reassurance that taking s from line spacing is a constraint rather than
% a crutch.
figure(73); clf;
set(gcf, 'Name', 'Fig 73: Period recovery', ...
         'Units', 'centimeters', 'Position', figurePosition);

for iPage = 1:numel(pages)
    plot(candidatePeriods, recoveryCurves(:, iPage), '-', 'LineWidth', 1.6, ...
        'Color', typeColors(iPage,:), ...
        'DisplayName', replace(pages(iPage).type, '_', ' '));
    hold on;
end
xline(quadratSide, 'k--', 'true s', 'LineWidth', 1.4, 'HandleVisibility', 'off');
xlabel('candidate period (px)'); ylabel('peak power relative to baseline');
legend('Location', 'northeast');
title('Does the periodicity metric recover the true quadrat side');
grid on; box off; hold off;

%% ======================================================================
%  FIG 74  The four metrics side by side
% ======================================================================
% Each metric normalized to its own maximum across pages, so that four
% quantities on different scales can be compared for agreement. Bars that
% rank the pages the same way are the agreement the brief requires before
% a composite is allowed.
figure(74); clf;
set(gcf, 'Name', 'Fig 74: Metric agreement', ...
         'Units', 'centimeters', 'Position', figurePosition);

normalizedMetrics = metricMatrix ./ max(abs(metricMatrix), [], 1, 'omitnan');
barHandle = bar(normalizedMetrics, 'grouped');
set(gca, 'XTickLabel', replace(calibration.type, '_', ' '), 'XTickLabelRotation', 20);
ylabel('metric value, scaled to its own maximum');
legend(barHandle, replace(metricNames, '_', ' '), 'Location', 'eastoutside');
title('Do the four definitions of L rank the pages the same way');
grid on; box off;

%% ======================================================================
%  FIG 75  Vertical co-occurrence detail
% ======================================================================
% Blobs per window for each page. Quadrat layout puts most occupied
% windows at two or three, running-line layout puts them all at one.
figure(75); clf;
set(gcf, 'Name', 'Fig 75: Blobs per window', ...
         'Units', 'centimeters', 'Position', figurePosition);

for iPage = 1:numel(pages)
    if pages(iPage).writing_axis == "vertical"
        cooccurrenceImage = pages(iPage).image';
    else
        cooccurrenceImage = pages(iPage).image;
    end
    [~, cooccurrenceResult] = vertical_cooccurrence(cooccurrenceImage, quadratSide, ...
        'Overlap', cooccurrenceOverlap, 'MinInk', minInkFraction);

    occupiedCounts = cooccurrenceResult.blobs_per_window(cooccurrenceResult.is_occupied);
    histogram(occupiedCounts, 'BinMethod', 'integers', 'Normalization', 'probability', ...
        'FaceColor', typeColors(iPage,:), 'FaceAlpha', 0.55, 'EdgeColor', 'none', ...
        'DisplayName', replace(pages(iPage).type, '_', ' '));
    hold on;
end
xlabel('vertically separated blobs in a window of width s');
ylabel('share of occupied windows');
legend('Location', 'northeast');
title('Vertical co-occurrence, the most interpretable definition of L');
grid on; box off; hold off;

%% ======================================================================
%  FIG 76  Boundary phase modulo s
% ======================================================================
% Metric 3 made visible. Boundaries concentrated at one phase mean a grid.
% Phase spread evenly around the circle means no grid.
figure(76); clf;
set(gcf, 'Name', 'Fig 76: Boundary phase modulo s', ...
         'Units', 'centimeters', 'Position', figurePosition);

for iPage = 1:numel(pages)
    profile = profilesByType{iPage}.profile;
    inkPresent = profile > (0.1 * max(profile));
    runStarts = find(diff([false; inkPresent]) == 1);
    [~, phaseResult] = boundary_phase_concentration(runStarts, quadratSide);

    polarhistogram(phaseResult.phase, 18, 'Normalization', 'probability', ...
        'FaceColor', typeColors(iPage,:), 'FaceAlpha', 0.45, ...
        'DisplayName', replace(pages(iPage).type, '_', ' '));
    hold on;
end
legend('Location', 'southoutside', 'Orientation', 'horizontal');
title('Phase of sign group boundaries modulo the quadrat side');

%% ---- save figures ------------------------------------------------------
if saveFigures
    figureNames = { ...
        71, 'layout_01_fig71_ink_profiles'; ...
        72, 'layout_01_fig72_autocorrelation'; ...
        73, 'layout_01_fig73_period_recovery'; ...
        74, 'layout_01_fig74_metric_agreement'; ...
        75, 'layout_01_fig75_blobs_per_window'; ...
        76, 'layout_01_fig76_boundary_phase'};
    for iFigure = 1:size(figureNames, 1)
        exportgraphics(figure(figureNames{iFigure,1}), ...
            fullfile(figureFolder, [figureNames{iFigure,2} '.png']), 'Resolution', 200);
    end
    fprintf('Wrote %d figures to %s\n', size(figureNames,1), figureFolder);
end

fprintf('\nDone.\n');
fprintf(['The next step needs page material. Once plates are binarized,\n' ...
         'add layout_02_real_pages.m following this script, estimate s from\n' ...
         'line spacing or column width, and write the per-text s to\n' ...
         'layout_quadrat_side.mat so that signs_02 can use normalization\n' ...
         'option 1 and put L and A on the same scale.\n']);
