%% signs_05_class_structure.m
% ========================================================================
%  QUADRATIC HIERATIC PIPELINE - SIGNS STEP 5:  proportion class structure
% ========================================================================
% The descriptive result, and the one an Egyptological reader will look
% for. Does the inventory fall into discrete proportion classes, and do
% the class centers sit near the simple fractions 1, 1/2, and 1/4?
%
% This is the original formulation of the question. It is reported as a
% description rather than as the paper's finding, since multimodality on
% its own does not distinguish quadrat affordance from any other source of
% discrete size classes. The measure that does that work is
% complementarity, in step 04.
%
% METHOD
% Gaussian mixture models on normalized height and on normalized width,
% with the component count chosen by BIC over a range. Component means are
% then compared to the simple fractions.
%
% ON THE DIP TEST
% The brief asks for Hartigan's dip test. MATLAB ships no implementation
% and this pipeline does not vendor one, so the modality evidence here
% rests on BIC model selection instead. That is a weaker instrument, since
% BIC will prefer several components for a skewed unimodal distribution.
% Before this goes in the paper, either add a dip test implementation or
% state plainly in the methods that modality is assessed by model
% selection. Flagged here rather than left silent.
%
% Requires: signs_normalized.mat   (step 02)
% Writes:   quadratic/signs/signs_class_structure.mat

clc; close all;
set(groot, 'defaultAxesFontName', 'Times New Roman');

%% ---- paths -------------------------------------------------------------
signsRoot = fileparts(mfilename('fullpath'));
quadRoot  = fileparts(signsRoot);
repoRoot  = fileparts(quadRoot);
addpath(quadRoot, signsRoot, fullfile(quadRoot,'layout'));

normalizedFile      = fullfile(signsRoot, 'signs_normalized.mat');
classStructureFile  = fullfile(signsRoot, 'signs_class_structure.mat');

%% ---- knobs -------------------------------------------------------------
componentRange   = 1:6;         % candidate mixture component counts
replicatesPerFit = 5;           % restarts, since EM finds local optima
regularization   = 1e-6;        % covariance regularization for fitgmdist
fitSeed          = 3;

simpleFractions  = [0.25 0.5 1];
nearFractionTolerance = 0.08;   % how close a component mean counts as near

epochsToFit = ["Mittleres Reich", "Neues Reich"];
dimensionsToFit = ["h_norm", "w_norm"];

saveFigures    = true;
figureFolder   = fullfile(repoRoot, 'figures', 'quadratic');
figurePosition = [1 1 20 12]*2;

%% ---- load --------------------------------------------------------------
load(normalizedFile, 'normalized');
hieratic = normalized(normalized.script == "hieratic", :);
fprintf('Loaded %d hieratic signs\n', height(hieratic));

%% ---- fit mixtures ------------------------------------------------------
rng(fitSeed);
fitResults = struct([]);
resultCounter = 0;

for iEpoch = 1:numel(epochsToFit)
    for iDimension = 1:numel(dimensionsToFit)

        epochRows = hieratic.epoch == epochsToFit(iEpoch);
        values = hieratic.(dimensionsToFit(iDimension))(epochRows);
        values = values(isfinite(values) & values > 0 & values < 3);

        if numel(values) < 200
            fprintf('Skipping %s / %s, only %d values\n', ...
                epochsToFit(iEpoch), dimensionsToFit(iDimension), numel(values));
            continue
        end

        bicByComponents = nan(numel(componentRange), 1);
        modelByComponents = cell(numel(componentRange), 1);

        for iComponents = 1:numel(componentRange)
            try
                model = fitgmdist(values, componentRange(iComponents), ...
                    'Replicates', replicatesPerFit, ...
                    'RegularizationValue', regularization, ...
                    'Options', statset('MaxIter', 500, 'Display', 'off'));
                bicByComponents(iComponents) = model.BIC;
                modelByComponents{iComponents} = model;
            catch fitError
                fprintf('  fit failed at k = %d (%s)\n', ...
                    componentRange(iComponents), fitError.message);
            end
        end

        [~, bestIndex] = min(bicByComponents);
        bestModel = modelByComponents{bestIndex};
        componentMeans = sort(bestModel.mu(:));
        componentWeights = bestModel.ComponentProportion(:);
        [~, meanOrder] = sort(bestModel.mu(:));
        componentWeights = componentWeights(meanOrder);

        % How close each component mean sits to a simple fraction.
        distanceToFraction = min(abs(componentMeans - simpleFractions), [], 2);
        nearFraction = distanceToFraction <= nearFractionTolerance;

        resultCounter = resultCounter + 1;
        fitResults(resultCounter).epoch            = epochsToFit(iEpoch);
        fitResults(resultCounter).dimension        = dimensionsToFit(iDimension);
        fitResults(resultCounter).n_values         = numel(values);
        fitResults(resultCounter).values           = values;
        fitResults(resultCounter).bic              = bicByComponents;
        fitResults(resultCounter).best_k           = componentRange(bestIndex);
        fitResults(resultCounter).model            = bestModel;
        fitResults(resultCounter).component_means  = componentMeans;
        fitResults(resultCounter).component_weights = componentWeights;
        fitResults(resultCounter).near_fraction    = nearFraction;

        fprintf('\n%s / %s  (n = %d)\n', epochsToFit(iEpoch), ...
            dimensionsToFit(iDimension), numel(values));
        fprintf('  BIC selects %d components\n', componentRange(bestIndex));
        for iComponent = 1:numel(componentMeans)
            if nearFraction(iComponent)
                fractionNote = "near a simple fraction";
            else
                fractionNote = "";
            end
            fprintf('    mean %.3f  weight %.3f  %s\n', ...
                componentMeans(iComponent), componentWeights(iComponent), fractionNote);
        end
        fprintf('  %d of %d component means sit near 1/4, 1/2 or 1\n', ...
            sum(nearFraction), numel(nearFraction));
    end
end

save(classStructureFile, 'fitResults', 'simpleFractions', 'nearFractionTolerance');
fprintf('\nSaved %s\n', classStructureFile);

%% ---- figures -----------------------------------------------------------
if saveFigures && ~exist(figureFolder, 'dir'); mkdir(figureFolder); end

%% ======================================================================
%  FIG 51  BIC against component count
% ======================================================================
% Model selection made visible. A shallow minimum means the component
% count is poorly determined and the class structure claim is weak, which
% is exactly the situation where the dip test would have been the better
% instrument.
figure(51); clf;
set(gcf, 'Name', 'Fig 51: BIC by component count', ...
         'Units', 'centimeters', 'Position', figurePosition);

for iResult = 1:numel(fitResults)
    plot(componentRange, fitResults(iResult).bic, 'o-', 'LineWidth', 1.6, ...
        'DisplayName', sprintf('%s, %s', fitResults(iResult).epoch, ...
        replace(fitResults(iResult).dimension, '_', ' ')));
    hold on;
end
xlabel('mixture components'); ylabel('BIC (lower is better)');
legend('Location', 'northeast', 'Interpreter', 'none');
title('Component count selection');
grid on; box off; hold off;

%% ======================================================================
%  FIG 52  Fitted mixtures on normalized height
% ======================================================================
figure(52); clf;
set(gcf, 'Name', 'Fig 52: Height mixtures', ...
         'Units', 'centimeters', 'Position', figurePosition);

heightResults = fitResults(strcmp([fitResults.dimension], "h_norm"));
evaluationGrid = linspace(0, 2, 600)';
resultColors = [0.35 0.45 0.60; 0.80 0.35 0.36];

for iResult = 1:numel(heightResults)
    histogram(heightResults(iResult).values, linspace(0,2,120), ...
        'Normalization', 'pdf', 'EdgeColor', 'none', ...
        'FaceColor', resultColors(min(iResult,2),:), 'FaceAlpha', 0.35, ...
        'DisplayName', sprintf('%s, data', heightResults(iResult).epoch));
    hold on;
    plot(evaluationGrid, pdf(heightResults(iResult).model, evaluationGrid), '-', ...
        'LineWidth', 2, 'Color', resultColors(min(iResult,2),:), ...
        'DisplayName', sprintf('%s, %d-component fit', ...
        heightResults(iResult).epoch, heightResults(iResult).best_k));
end
for fraction = simpleFractions
    xline(fraction, 'k:', sprintf('%g', fraction), 'HandleVisibility', 'off');
end
xlabel('normalized height'); ylabel('density');
legend('Location', 'northeast');
title('Normalized height, fitted mixtures against simple fractions');
grid on; box off; hold off;

%% ======================================================================
%  FIG 53  Fitted mixtures on normalized width
% ======================================================================
figure(53); clf;
set(gcf, 'Name', 'Fig 53: Width mixtures', ...
         'Units', 'centimeters', 'Position', figurePosition);

widthResults = fitResults(strcmp([fitResults.dimension], "w_norm"));
for iResult = 1:numel(widthResults)
    histogram(widthResults(iResult).values, linspace(0,2,120), ...
        'Normalization', 'pdf', 'EdgeColor', 'none', ...
        'FaceColor', resultColors(min(iResult,2),:), 'FaceAlpha', 0.35, ...
        'DisplayName', sprintf('%s, data', widthResults(iResult).epoch));
    hold on;
    plot(evaluationGrid, pdf(widthResults(iResult).model, evaluationGrid), '-', ...
        'LineWidth', 2, 'Color', resultColors(min(iResult,2),:), ...
        'DisplayName', sprintf('%s, %d-component fit', ...
        widthResults(iResult).epoch, widthResults(iResult).best_k));
end
for fraction = simpleFractions
    xline(fraction, 'k:', sprintf('%g', fraction), 'HandleVisibility', 'off');
end
xlabel('normalized width'); ylabel('density');
legend('Location', 'northeast');
title('Normalized width, fitted mixtures against simple fractions');
grid on; box off; hold off;

%% ======================================================================
%  FIG 54  Component means against the simple fractions
% ======================================================================
% The claim in one panel. Component means clustering on the dotted lines
% is the descriptive version of quadrat affordance. Means scattered
% between them are the Section 5 null made visible.
figure(54); clf;
set(gcf, 'Name', 'Fig 54: Component means vs simple fractions', ...
         'Units', 'centimeters', 'Position', figurePosition);

for iResult = 1:numel(fitResults)
    yPosition = iResult * ones(size(fitResults(iResult).component_means));
    scatter(fitResults(iResult).component_means, yPosition, ...
        200 * fitResults(iResult).component_weights + 20, ...
        'filled', 'MarkerFaceAlpha', 0.7);
    hold on;
end
for fraction = simpleFractions
    xline(fraction, 'k:', sprintf('%g', fraction), 'LineWidth', 1.2);
end
resultLabels = arrayfun(@(r) sprintf('%s, %s', r.epoch, replace(r.dimension,'_',' ')), ...
    fitResults, 'UniformOutput', false);
set(gca, 'YTick', 1:numel(fitResults), 'YTickLabel', resultLabels);
xlim([0 2]); ylim([0.5, numel(fitResults)+0.5]);
xlabel('component mean (normalized units)');
title('Mixture component means, marker area proportional to component weight');
grid on; box off; hold off;

%% ---- save figures ------------------------------------------------------
if saveFigures
    figureNames = { ...
        51, 'signs_05_fig51_bic_by_components'; ...
        52, 'signs_05_fig52_height_mixtures'; ...
        53, 'signs_05_fig53_width_mixtures'; ...
        54, 'signs_05_fig54_component_means'};
    for iFigure = 1:size(figureNames, 1)
        exportgraphics(figure(figureNames{iFigure,1}), ...
            fullfile(figureFolder, [figureNames{iFigure,2} '.png']), 'Resolution', 200);
    end
    fprintf('Wrote %d figures to %s\n', size(figureNames,1), figureFolder);
end

fprintf('\nDone. The signs half is complete.\n');
fprintf('Next: layout/layout_00_synthetic_pages.m for the L metrics.\n');
