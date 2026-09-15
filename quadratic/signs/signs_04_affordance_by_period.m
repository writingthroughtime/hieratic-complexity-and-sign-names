%% signs_04_affordance_by_period.m
% ========================================================================
%  QUADRATIC HIERATIC PIPELINE - SIGNS STEP 4:  A over time and script
% ========================================================================
% Computes A, shape affordance, per epoch and per script, and produces the
% sign half of the paper's main result.
%
% A has two components, reported separately throughout because they answer
% different objections:
%   slot fit          how close the inventory's proportions sit to the
%                     canonical quadrat slots. A regularity measure.
%   complementarity   whether the inventory contains the partners needed
%                     to fill a square. The measure that rejects the
%                     Section 5 null. This is the primary series.
%
% LEVEL OF ANALYSIS
% A is an inventory-level measure, so tokens are aggregated to graphemes
% before scoring. Each grapheme contributes the median of its normalized
% token dimensions within the cell. Scoring tokens instead would let a
% single frequent grapheme carry the inventory, which answers a question
% about text composition rather than about the sign inventory.
%
% UNCERTAINTY
% Confidence intervals come from a text-block bootstrap, resampling whole
% TEXTS with replacement within each cell, because sign instances from one
% manuscript are not independent. This follows the convention the genre
% paper established in genre_paper_03_register_scale.m.
%
% Requires: signs_normalized.mat   (step 02)
%           a PASS from signs_03_metric_null_test.m
% Writes:   quadratic/signs/signs_affordance.mat
%           quadratic/signs/signs_affordance_by_cell.csv
%           quadratic/signs/signs_affordance_by_genre.csv

clc; close all;
set(groot, 'defaultAxesFontName', 'Times New Roman');

%% ---- paths -------------------------------------------------------------
signsRoot = fileparts(mfilename('fullpath'));
quadRoot  = fileparts(signsRoot);
repoRoot  = fileparts(quadRoot);
addpath(quadRoot, signsRoot, fullfile(quadRoot,'layout'));

normalizedFile   = fullfile(signsRoot, 'signs_normalized.mat');
affordanceFile   = fullfile(signsRoot, 'signs_affordance.mat');
cellCsvFile      = fullfile(signsRoot, 'signs_affordance_by_cell.csv');
genreCsvFile     = fullfile(signsRoot, 'signs_affordance_by_genre.csv');

%% ---- knobs -------------------------------------------------------------
tolerance        = 0.12;   % must sit below the ceiling reported by step 03
minGraphemesPerCell = 20;  % cells thinner than this are reported but not plotted
minTokensPerGrapheme = 2;  % tokens needed before a grapheme's median is used
nBootstrap       = 2000;
bootstrapSeed    = 11;

scriptsToScore = ["hieratic", "cursive_hieroglyphic"];

% Chronological epoch order, used for every axis in this script.
epochOrder = ["Altes Reich","Erste Zwischenzeit","Mittleres Reich", ...
              "Zweite Zwischenzeit","Neues Reich","Dritte Zwischenzeit", ...
              "Spätzeit","Griechisch-römische Zeit"];

% Genres grouped by how close the tradition sits to hieroglyphic writing.
% Explanation 2 in the brief predicts the affordance decays fastest where
% the hieroglyphic connection is weakest, so this grouping is the test
% rather than a cosmetic label.
hieroglyphicAdjacentGenres = ["Totenbuch","Mythologischer Text","Religiöser Text", ...
                              "Ritualtext","Hymnus","Funerärer Text"];
documentaryGenres          = ["Administrativer Text","Brief","Rechtstext", ...
                              "Liste","Abrechnung","Quittung"];

saveFigures    = true;
figureFolder   = fullfile(repoRoot, 'figures', 'quadratic');
figurePosition = [1 1 20 12]*2;

scriptColors = [0.35 0.45 0.60;   % hieratic
                0.80 0.35 0.36];  % cursive hieroglyphic

%% ---- load --------------------------------------------------------------
load(normalizedFile, 'normalized');
slots = quadrat_slots();
fprintf('Loaded %d normalized signs\n', height(normalized));

normalized = normalized(ismember(normalized.script, scriptsToScore), :);
normalized = normalized(ismember(normalized.epoch, epochOrder), :);
fprintf('In scope: %d signs, %d scripts, %d epochs\n', height(normalized), ...
    numel(unique(normalized.script)), numel(unique(normalized.epoch)));

%% ---- aggregate tokens to graphemes within each cell --------------------
% One row per (script, epoch, grapheme), holding the median normalized
% dimensions and the token count behind them.
[cellGroup, cellScript, cellEpoch, cellMdc] = findgroups( ...
    normalized.script, normalized.epoch, normalized.mdc);

graphemes = table;
graphemes.script   = cellScript;
graphemes.epoch    = cellEpoch;
graphemes.mdc      = cellMdc;
graphemes.w        = splitapply(@median, normalized.w_norm, cellGroup);
graphemes.h        = splitapply(@median, normalized.h_norm, cellGroup);
graphemes.n_tokens = splitapply(@numel,  normalized.w_norm, cellGroup);
graphemes.date     = splitapply(@median, normalized.date,   cellGroup);

graphemes = graphemes(graphemes.n_tokens >= minTokensPerGrapheme, :);
fprintf('Aggregated to %d grapheme-by-cell rows (at least %d tokens each)\n', ...
    height(graphemes), minTokensPerGrapheme);

% Weight each grapheme by how often it is attested in the cell, so a rare
% form does not count as a partner on equal terms with a common one.
graphemes.weight = graphemes.n_tokens;

%% ---- score every cell --------------------------------------------------
rng(bootstrapSeed);

cellRows = unique(graphemes(:, {'script','epoch'}), 'rows');
nCells = height(cellRows);

cellResults = table;
cellResults.script          = cellRows.script;
cellResults.epoch           = cellRows.epoch;
cellResults.n_graphemes     = nan(nCells,1);
cellResults.n_tokens        = nan(nCells,1);
cellResults.n_texts         = nan(nCells,1);
cellResults.date            = nan(nCells,1);
cellResults.median_residual = nan(nCells,1);
cellResults.complementarity = nan(nCells,1);
cellResults.compl_ci_lo     = nan(nCells,1);
cellResults.compl_ci_hi     = nan(nCells,1);

for iCell = 1:nCells

    inCell = graphemes.script == cellRows.script(iCell) & ...
             graphemes.epoch  == cellRows.epoch(iCell);
    cellGraphemes = graphemes(inCell, :);

    inCellTokens = normalized.script == cellRows.script(iCell) & ...
                   normalized.epoch  == cellRows.epoch(iCell);
    cellTokens = normalized(inCellTokens, :);

    cellResults.n_graphemes(iCell) = height(cellGraphemes);
    cellResults.n_tokens(iCell)    = height(cellTokens);
    cellResults.n_texts(iCell)     = numel(unique(cellTokens.text));
    cellResults.date(iCell)        = median(cellGraphemes.date, 'omitnan');

    residual = slot_fit_residuals(cellGraphemes.w, cellGraphemes.h, slots);
    cellResults.median_residual(iCell) = median(residual, 'omitnan');

    [~, complementarity] = complementarity_index(cellGraphemes.w, cellGraphemes.h, ...
        'Weights', cellGraphemes.weight, 'Tolerance', tolerance);
    cellResults.complementarity(iCell) = complementarity;

    % Text-block bootstrap. Resample whole texts, rebuild the grapheme
    % inventory from the resampled tokens, and rescore. This propagates
    % the fact that a cell resting on five manuscripts is a cell resting
    % on five manuscripts.
    textNames = unique(cellTokens.text);
    nTexts = numel(textNames);
    if nTexts < 2 || height(cellGraphemes) < minGraphemesPerCell
        continue
    end

    bootstrapIndex = nan(nBootstrap, 1);
    for iBoot = 1:nBootstrap
        resampledTexts = textNames(randi(nTexts, nTexts, 1));
        resampledTokens = cellTokens(ismember(cellTokens.text, resampledTexts), :);

        [bootGroup, bootMdc] = findgroups(resampledTokens.mdc);
        bootW = splitapply(@median, resampledTokens.w_norm, bootGroup);
        bootH = splitapply(@median, resampledTokens.h_norm, bootGroup);
        bootWeight = splitapply(@numel, resampledTokens.w_norm, bootGroup);

        [~, bootstrapIndex(iBoot)] = complementarity_index(bootW, bootH, ...
            'Weights', bootWeight, 'Tolerance', tolerance);
    end

    cellResults.compl_ci_lo(iCell) = prctile(bootstrapIndex,  2.5);
    cellResults.compl_ci_hi(iCell) = prctile(bootstrapIndex, 97.5);
end

% Chronological order for reporting and plotting.
[~, epochRank] = ismember(cellResults.epoch, epochOrder);
cellResults.epoch_rank = epochRank;
cellResults = sortrows(cellResults, {'script','epoch_rank'});

disp(' ');
disp('A by cell:');
disp(cellResults);
writetable(cellResults, cellCsvFile);
fprintf('Wrote %s\n', cellCsvFile);

%% ---- A by genre, the test of explanation 2 -----------------------------
% The prediction: the affordance decays fastest in traditions with the
% weakest hieroglyphic connection, meaning documentary hieratic, and
% slowest where transcription between scripts was routine, meaning
% funerary and religious material.
hieraticTokens = normalized(normalized.script == "hieratic", :);
hieraticTokens.genre_group = repmat("other", height(hieraticTokens), 1);
hieraticTokens.genre_group(ismember(hieraticTokens.genre, hieroglyphicAdjacentGenres)) = "hieroglyphic_adjacent";
hieraticTokens.genre_group(ismember(hieraticTokens.genre, documentaryGenres)) = "documentary";

genreGroupsToScore = ["hieroglyphic_adjacent", "documentary"];

% Accumulated into plain arrays and turned into a table at the end. Growing
% a table by indexed field assignment fails when the table starts empty.
genreEpoch      = strings(0,1);
genreGroupName  = strings(0,1);
genreNGraphemes = [];
genreNTokens    = [];
genreNTexts     = [];
genreDate       = [];
genreComplementarityValue = [];
genreResidualValue        = [];

for iEpoch = 1:numel(epochOrder)
    for iGroup = 1:numel(genreGroupsToScore)

        inGenreCell = hieraticTokens.epoch == epochOrder(iEpoch) & ...
                      hieraticTokens.genre_group == genreGroupsToScore(iGroup);
        if sum(inGenreCell) < 50
            continue
        end
        genreTokens = hieraticTokens(inGenreCell, :);

        [genreGroup, ~] = findgroups(genreTokens.mdc);
        genreW = splitapply(@median, genreTokens.w_norm, genreGroup);
        genreH = splitapply(@median, genreTokens.h_norm, genreGroup);
        genreWeight = splitapply(@numel, genreTokens.w_norm, genreGroup);

        if numel(genreW) < minGraphemesPerCell
            continue
        end

        [~, genreComplementarity] = complementarity_index(genreW, genreH, ...
            'Weights', genreWeight, 'Tolerance', tolerance);
        genreResidual = slot_fit_residuals(genreW, genreH, slots);

        genreEpoch(end+1,1)      = epochOrder(iEpoch);
        genreGroupName(end+1,1)  = genreGroupsToScore(iGroup);
        genreNGraphemes(end+1,1) = numel(genreW);
        genreNTokens(end+1,1)    = height(genreTokens);
        genreNTexts(end+1,1)     = numel(unique(genreTokens.text));
        genreDate(end+1,1)       = median(genreTokens.date, 'omitnan');
        genreComplementarityValue(end+1,1) = genreComplementarity;
        genreResidualValue(end+1,1)        = median(genreResidual, 'omitnan');
    end
end

genreCells = table(genreEpoch, genreGroupName, genreNGraphemes, genreNTokens, ...
    genreNTexts, genreDate, genreComplementarityValue, genreResidualValue, ...
    'VariableNames', {'epoch','genre_group','n_graphemes','n_tokens', ...
                      'n_texts','date','complementarity','median_residual'});

if height(genreCells) > 0
    disp(' ');
    disp('A by genre group, hieratic only (explanation 2):');
    disp(genreCells);
    writetable(genreCells, genreCsvFile);
    fprintf('Wrote %s\n', genreCsvFile);
else
    fprintf('\nNo genre cell met the minimum counts. Genre test not run.\n');
end

save(affordanceFile, 'cellResults', 'genreCells', 'graphemes', 'tolerance');
fprintf('Saved %s\n', affordanceFile);

%% ---- figures -----------------------------------------------------------
if saveFigures && ~exist(figureFolder, 'dir'); mkdir(figureFolder); end

plottableCells = cellResults(cellResults.n_graphemes >= minGraphemesPerCell, :);

%% ======================================================================
%  FIG 41  A over time, by script
% ======================================================================
% The sign half of the paper's Figure 1. The layout series is added in the
% joint figure once the L pipeline has page material.
figure(41); clf;
set(gcf, 'Name', 'Fig 41: Complementarity over time by script', ...
         'Units', 'centimeters', 'Position', figurePosition);

for iScript = 1:numel(scriptsToScore)
    scriptCells = plottableCells(plottableCells.script == scriptsToScore(iScript), :);
    if height(scriptCells) == 0; continue; end

    errorbar(scriptCells.date, scriptCells.complementarity, ...
        scriptCells.complementarity - scriptCells.compl_ci_lo, ...
        scriptCells.compl_ci_hi - scriptCells.complementarity, ...
        'o-', 'LineWidth', 1.8, 'MarkerSize', 7, ...
        'Color', scriptColors(iScript,:), 'MarkerFaceColor', scriptColors(iScript,:), ...
        'DisplayName', replace(scriptsToScore(iScript), '_', ' '));
    hold on;
end
xlabel('date (midpoint, negative BCE)'); ylabel('complementarity index (A)');
ylim([0 1.05]);
legend('Location', 'southwest');
title('Shape affordance over time, with text-block bootstrap intervals');
grid on; box off; hold off;

%% ======================================================================
%  FIG 42  Slot-fit residual over time
% ======================================================================
% The regularity component, plotted separately. If this stays flat while
% complementarity falls, the inventory kept its regularity and lost its
% combinability, which is a sharper version of the paper's claim.
figure(42); clf;
set(gcf, 'Name', 'Fig 42: Slot-fit residual over time', ...
         'Units', 'centimeters', 'Position', figurePosition);

for iScript = 1:numel(scriptsToScore)
    scriptCells = plottableCells(plottableCells.script == scriptsToScore(iScript), :);
    if height(scriptCells) == 0; continue; end
    plot(scriptCells.date, scriptCells.median_residual, 'o-', 'LineWidth', 1.8, ...
        'MarkerSize', 7, 'Color', scriptColors(iScript,:), ...
        'MarkerFaceColor', scriptColors(iScript,:), ...
        'DisplayName', replace(scriptsToScore(iScript), '_', ' '));
    hold on;
end
xlabel('date (midpoint, negative BCE)'); ylabel('median distance to nearest slot');
legend('Location', 'northwest');
title('Regularity component of A over time');
grid on; box off; hold off;

%% ======================================================================
%  FIG 43  A made visible, the paper's Figure 3
% ======================================================================
% One point per grapheme, colored by epoch, with the canonical slots
% overlaid. This is the figure an Egyptological reader will look at first.
figure(43); clf;
set(gcf, 'Name', 'Fig 43: Grapheme dimensions with quadrat slots', ...
         'Units', 'centimeters', 'Position', figurePosition);

hieraticGraphemes = graphemes(graphemes.script == "hieratic", :);
epochsPresent = epochOrder(ismember(epochOrder, unique(hieraticGraphemes.epoch)));
epochColors = parula(numel(epochsPresent));

for iEpoch = 1:numel(epochsPresent)
    inEpoch = hieraticGraphemes.epoch == epochsPresent(iEpoch);
    scatter(hieraticGraphemes.w(inEpoch), hieraticGraphemes.h(inEpoch), 18, ...
        epochColors(iEpoch,:), 'filled', 'MarkerFaceAlpha', 0.55, ...
        'DisplayName', epochsPresent(iEpoch));
    hold on;
end
plot(slots.w, slots.h, 'kp', 'MarkerSize', 18, 'MarkerFaceColor', 'k', ...
    'DisplayName', 'canonical slots');
for iSlot = 1:height(slots)
    rectangle('Position', [0 0 slots.w(iSlot) slots.h(iSlot)], ...
        'EdgeColor', [0 0 0 0.25], 'LineStyle', '--');
end
axis equal; xlim([0 1.6]); ylim([0 1.6]);
xlabel('normalized width'); ylabel('normalized height');
legend('Location', 'eastoutside');
title('Grapheme dimensions against the canonical quadrat slots, hieratic');
grid on; box off; hold off;

%% ======================================================================
%  FIG 44  Which tiling route carries each cell
% ======================================================================
% Complementarity can be satisfied four ways, and they mean different
% things. A cell held up entirely by full-height signs is not the same as
% one with live stacking and pairing routes, so the composition matters
% for the interpretation even when the index is identical.
figure(44); clf;
set(gcf, 'Name', 'Fig 44: Tiling route composition', ...
         'Units', 'centimeters', 'Position', figurePosition);

hieraticCells = plottableCells(plottableCells.script == "hieratic", :);
routeMatrix = nan(height(hieraticCells), 4);
for iCell = 1:height(hieraticCells)
    inCell = graphemes.script == "hieratic" & graphemes.epoch == hieraticCells.epoch(iCell);
    cellGraphemes = graphemes(inCell, :);
    [~, ~, details] = complementarity_index(cellGraphemes.w, cellGraphemes.h, ...
        'Weights', cellGraphemes.weight, 'Tolerance', tolerance);
    routeMatrix(iCell,:) = [details.weight_solo, details.weight_stacked, ...
                            details.weight_side_by_side, details.weight_quartered];
end

bar(routeMatrix, 'stacked');
set(gca, 'XTick', 1:height(hieraticCells), 'XTickLabel', hieraticCells.epoch, ...
    'XTickLabelRotation', 30);
ylabel('weighted share satisfied by route');
legend({'solo','stacked','side by side','quartered'}, 'Location', 'eastoutside');
title('How complementarity is satisfied in each epoch, hieratic');
box off;

%% ======================================================================
%  FIG 45  A by genre group, the test of explanation 2
% ======================================================================
% The prediction is that the documentary series falls below the
% hieroglyphic-adjacent series and falls sooner. A crossing or a null
% result here is worth as much to the paper as a confirmation, since
% explanation 2 is one of four and they are not exclusive.
figure(45); clf;
set(gcf, 'Name', 'Fig 45: A by genre group', ...
         'Units', 'centimeters', 'Position', figurePosition);

if height(genreCells) > 0
    genreColors = [0.25 0.50 0.35; 0.80 0.35 0.36];
    for iGroup = 1:numel(genreGroupsToScore)
        inGroup = genreCells.genre_group == genreGroupsToScore(iGroup);
        if ~any(inGroup); continue; end
        plot(genreCells.date(inGroup), genreCells.complementarity(inGroup), 'o-', ...
            'LineWidth', 1.8, 'MarkerSize', 7, 'Color', genreColors(iGroup,:), ...
            'MarkerFaceColor', genreColors(iGroup,:), ...
            'DisplayName', replace(genreGroupsToScore(iGroup), '_', ' '));
        hold on;
    end
    xlabel('date (midpoint, negative BCE)'); ylabel('complementarity index (A)');
    ylim([0 1.05]); legend('Location', 'southwest');
    title('Affordance by closeness of the genre to hieroglyphic writing');
else
    text(0.5, 0.5, 'No genre cell met the minimum counts', ...
        'HorizontalAlignment', 'center', 'FontSize', 14);
    axis off;
end
grid on; box off; hold off;

%% ======================================================================
%  FIG 46  Cell sizes behind every estimate
% ======================================================================
% Printed as a figure rather than only as a table, because the cursive
% hieroglyphic cells are small enough that their intervals dominate the
% interpretation and that should be visible next to the result.
figure(46); clf;
set(gcf, 'Name', 'Fig 46: Cell sizes', ...
         'Units', 'centimeters', 'Position', figurePosition);

barHandle = bar([cellResults.n_graphemes, cellResults.n_texts], 'grouped');
cellLabels = cellResults.epoch + " / " + replace(cellResults.script, '_', ' ');
set(gca, 'XTick', 1:height(cellResults), 'XTickLabel', cellLabels, ...
    'XTickLabelRotation', 40, 'YScale', 'log');
ylabel('count (log scale)');
legend(barHandle, {'graphemes','texts'}, 'Location', 'northwest');
yline(minGraphemesPerCell, 'r--', 'plotting threshold', 'HandleVisibility', 'off');
title('Sample behind every cell estimate');
grid on; box off;

%% ---- save figures ------------------------------------------------------
if saveFigures
    figureNames = { ...
        41, 'signs_04_fig41_complementarity_over_time'; ...
        42, 'signs_04_fig42_residual_over_time'; ...
        43, 'signs_04_fig43_grapheme_dimensions_slots'; ...
        44, 'signs_04_fig44_route_composition'; ...
        45, 'signs_04_fig45_by_genre_group'; ...
        46, 'signs_04_fig46_cell_sizes'};
    for iFigure = 1:size(figureNames, 1)
        exportgraphics(figure(figureNames{iFigure,1}), ...
            fullfile(figureFolder, [figureNames{iFigure,2} '.png']), 'Resolution', 200);
    end
    fprintf('Wrote %d figures to %s\n', size(figureNames,1), figureFolder);
end

fprintf('\nDone. Next: signs_05_class_structure.m\n');
