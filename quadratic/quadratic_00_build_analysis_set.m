%% quadratic_00_build_analysis_set.m
% ========================================================================
%  QUADRATIC HIERATIC PIPELINE - STEP 0:  shared analysis set
% ========================================================================
% Builds the one table that both halves of the paper consume, joining
% AKU-PAL sign records to epoch dates and to text-level genre metadata.
%
% This deliberately does NOT reuse sign_list.mat from the complexity
% pipeline. data_prep_01_populate_sign_list.m filters to
% schriftart == "Hieratisch" and therefore drops every cursive
% hieroglyphic sign, which is exactly the comparison this paper needs.
% The loader below keeps all script types and applies its own exclusions.
%
% PIPELINE (run in order, each step saves what the next one needs):
%   quadratic_00_build_analysis_set.m        -> quadratic_analysis_set.mat
%   signs/signs_01_extract_bounding_boxes.m  -> signs_bounding_boxes.mat
%   signs/signs_02_normalize_within_manuscript.m -> signs_normalized.mat
%   signs/signs_03_metric_null_test.m        (gate, no data outputs)
%   signs/signs_04_affordance_by_period.m    -> signs_affordance.mat, CSVs
%   signs/signs_05_class_structure.m         -> signs_class_structure.mat
%   layout/layout_00_synthetic_pages.m       -> layout_synthetic_pages.mat
%   layout/layout_01_metric_calibration.m    -> layout_calibration.mat, CSV
%
% EXPECTED CONSOLE OUTPUT (from the September 2026 AKU-PAL scrape):
%   raw records                37,617
%   hieratic                   37,098
%   cursive hieroglyphic          435
%   hieroglyphic                   64
%   pseudo-hieratic                16
%   SVG file missing on disk    5,752
%
% Requires: aku-pal/sign_core.csv , dates.csv , texts.csv
% Writes:   quadratic/quadratic_analysis_set.mat
% Read-only with respect to everything in the repository root.

clc; close all;
set(groot, 'defaultAxesFontName', 'Times New Roman');

%% ---- paths -------------------------------------------------------------
% Locate the repository root from this file, so the script runs from any
% current folder without changing it.
quadRoot = fileparts(mfilename('fullpath'));
repoRoot = fileparts(quadRoot);
addpath(quadRoot, fullfile(quadRoot,'signs'), fullfile(quadRoot,'layout'));

signCoreFile  = fullfile(repoRoot, 'aku-pal', 'sign_core.csv');
datesFile     = fullfile(repoRoot, 'dates.csv');
textsFile     = fullfile(repoRoot, 'texts.csv');
svgFolder     = fullfile(repoRoot, 'aku-pal', 'svgs', 'ht');
tiffFolder    = fullfile(repoRoot, 'aku-pal', 'tiffs', 'ht');

%% ---- knobs -------------------------------------------------------------
analysisSetFile = fullfile(quadRoot, 'quadratic_analysis_set.mat');

% Minimum attestations a grapheme needs within an epoch to enter the
% diachronic analysis. Set low here and tighten per analysis, since the
% right threshold differs between the inventory-level and the
% grapheme-level questions.
minAttestationsPerEpoch = 3;

% MdC separators that mark a ligature or a sign group rather than a single
% sign. A group's bounding box is not one sign's dimensions, so these are
% excluded before any measurement. data_prep_03 normalizes ":" and "&" to
% "-" upstream, so all four are checked here.
groupSeparators = ["-", ":", "*", "&"];

% AKU-PAL script labels mapped to short English names used throughout.
scriptLabelMap = [ ...
    "Hieratisch",          "hieratic"; ...
    "Kursivhieroglyphen",  "cursive_hieroglyphic"; ...
    "Hieroglyphen",        "hieroglyphic"; ...
    "Pseudohieratisch",    "pseudo_hieratic"];

% Epochs carrying the two by two design, in chronological order. Later
% epochs stay in the table and are excluded only where a script says so.
designEpochs = ["Mittleres Reich", "Neues Reich"];

saveFigures    = true;
figureFolder   = fullfile(repoRoot, 'figures', 'quadratic');
figurePosition = [1 1 20 12]*2;   % cm, doubled, house style

%% ---- load sign records -------------------------------------------------
fprintf('Reading %s\n', signCoreFile);

opts = detectImportOptions(signCoreFile, ...
    'Delimiter', ',', 'TextType', 'string', 'Encoding', 'UTF-8');
opts = setvartype(opts, {'sign_id','grapheme_id'}, 'int32');
opts = setvartype(opts, ...
    {'mdc','ht_local_path','schriftart','text','datierung','datierung_href'}, 'string');
opts.VariableNamingRule = 'preserve';

signCore = readtable(signCoreFile, opts);
nRaw = height(signCore);
fprintf('Raw records: %d\n', nRaw);

%% ---- normalize MdC and map script labels -------------------------------
% Same manual corrections the complexity pipeline applies in
% data_prep_03, kept identical so the two pipelines agree on grapheme
% identity.
signCore.mdc(signCore.mdc == "2") = "Z4A";
signCore.mdc(signCore.mdc == "3") = "Z2";
signCore.mdc = replace(signCore.mdc, ":", "-");
signCore.mdc = replace(signCore.mdc, "&", "-");

signCore.script = strings(nRaw, 1);
for iLabel = 1:size(scriptLabelMap, 1)
    isLabel = signCore.schriftart == scriptLabelMap(iLabel, 1);
    signCore.script(isLabel) = scriptLabelMap(iLabel, 2);
end
signCore.script(signCore.script == "") = "unknown";

fprintf('\nRecords by script:\n');
[scriptGroup, scriptNames] = findgroups(signCore.script);
scriptCounts = splitapply(@numel, signCore.script, scriptGroup);
for iScript = 1:numel(scriptNames)
    fprintf('  %-22s %6d\n', scriptNames(iScript), scriptCounts(iScript));
end

%% ---- join epoch and absolute dates -------------------------------------
datesTable = readtable(datesFile, ...
    'TextType', 'string', 'Encoding', 'UTF-8', 'VariableNamingRule', 'preserve');

[dateFound, dateLoc] = ismember(signCore.datierung, datesTable.datierung);
signCore.epoch          = strings(nRaw, 1);
signCore.date_start     = nan(nRaw, 1);
signCore.date_end       = nan(nRaw, 1);
signCore.epoch_start    = nan(nRaw, 1);
signCore.epoch_end      = nan(nRaw, 1);

signCore.epoch(dateFound)       = datesTable.epoche(dateLoc(dateFound));
signCore.date_start(dateFound)  = datesTable.startdatum(dateLoc(dateFound));
signCore.date_end(dateFound)    = datesTable.enddatum(dateLoc(dateFound));
signCore.epoch_start(dateFound) = datesTable.epoche_startdatum(dateLoc(dateFound));
signCore.epoch_end(dateFound)   = datesTable.epoche_enddatum(dateLoc(dateFound));

% Midpoint of the dating range, negative for BCE, the same convention the
% complexity pipeline uses.
signCore.date       = (signCore.date_start  + signCore.date_end)  / 2;
signCore.epoch_date = (signCore.epoch_start + signCore.epoch_end) / 2;

fprintf('\nDating resolved for %d of %d records (%.1f%%)\n', ...
    sum(dateFound), nRaw, 100*sum(dateFound)/nRaw);

%% ---- join text-level genre and register --------------------------------
textsTable = readtable(textsFile, ...
    'TextType', 'string', 'Encoding', 'UTF-8', 'VariableNamingRule', 'preserve');

[textFound, textLoc] = ismember(signCore.text, textsTable.text);
signCore.genre       = strings(nRaw, 1);
signCore.register    = strings(nRaw, 1);
signCore.text_length = nan(nRaw, 1);

signCore.genre(textFound)       = textsTable.genre(textLoc(textFound));
signCore.register(textFound)    = textsTable.register(textLoc(textFound));
signCore.text_length(textFound) = textsTable.n_signs(textLoc(textFound));

fprintf('Genre resolved for %d of %d records (%.1f%%)\n', ...
    sum(textFound), nRaw, 100*sum(textFound)/nRaw);

%% ---- resolve image files -----------------------------------------------
% The SVG outlines are the archival source and are in version control. The
% TIFFs are rasterized from them by aku-pal/svg_to_tiff.py and are the
% thing the bounding box step actually reads, because cairosvg renders each
% SVG at its own declared size, so TIFF pixel dimensions stay proportional
% to the SVG's declared millimeters across the whole set.
signCore.svg_path  = fullfile(svgFolder,  "ht_" + string(signCore.sign_id) + ".svg");
signCore.tiff_path = fullfile(tiffFolder, "ht_" + string(signCore.sign_id) + ".tiff");

signCore.svg_found  = isfile(signCore.svg_path);
signCore.tiff_found = isfile(signCore.tiff_path);

fprintf('\nSVG present:  %6d of %d (%d missing)\n', ...
    sum(signCore.svg_found), nRaw, sum(~signCore.svg_found));
fprintf('TIFF present: %6d of %d (%d missing)\n', ...
    sum(signCore.tiff_found), nRaw, sum(~signCore.tiff_found));
if sum(~signCore.tiff_found) > sum(~signCore.svg_found)
    fprintf(['  TIFFs are gitignored. Regenerate with:\n' ...
             '    python aku-pal/svg_to_tiff.py ./svgs/ht ./tiffs/ht --scale 1 --dpi 600\n']);
end

%% ---- exclusions --------------------------------------------------------
% Applied here rather than per analysis so that every downstream script
% works from the same set and every exclusion count is reported once.
signCore.is_group = contains(signCore.mdc, groupSeparators);

% Damaged and partial signs are named as an exclusion in the brief. The
% AKU-PAL core export carries no damage flag, so this is a placeholder
% that stays false until a damage field is obtained from Mainz. Leaving it
% in the table keeps the exclusion visible rather than silently dropped.
signCore.is_damaged = false(nRaw, 1);

signCore.excluded_reason = strings(nRaw, 1);
signCore.excluded_reason(~signCore.svg_found)  = "no_image";
signCore.excluded_reason(signCore.is_group)    = "sign_group";
signCore.excluded_reason(signCore.is_damaged)  = "damaged";
signCore.excluded_reason(ismissing(signCore.epoch) | signCore.epoch == "") = "no_epoch";

keep = signCore.excluded_reason == "";

fprintf('\nExclusions:\n');
[exclusionGroup, exclusionNames] = findgroups(signCore.excluded_reason(~keep));
exclusionCounts = splitapply(@numel, signCore.excluded_reason(~keep), exclusionGroup);
for iExclusion = 1:numel(exclusionNames)
    fprintf('  %-12s %6d\n', exclusionNames(iExclusion), exclusionCounts(iExclusion));
end
fprintf('  %-12s %6d\n', 'retained', sum(keep));

%% ---- assemble the slim analysis table ----------------------------------
signs = table;
signs.sign_id      = signCore.sign_id(keep);
signs.mdc          = signCore.mdc(keep);
signs.script       = signCore.script(keep);
signs.text         = signCore.text(keep);
signs.epoch        = signCore.epoch(keep);
signs.date         = signCore.date(keep);
signs.epoch_date   = signCore.epoch_date(keep);
signs.genre        = signCore.genre(keep);
signs.register     = signCore.register(keep);
signs.text_length  = signCore.text_length(keep);
signs.svg_path     = signCore.svg_path(keep);
signs.tiff_path    = signCore.tiff_path(keep);
signs.tiff_found   = signCore.tiff_found(keep);

% Attestations of this grapheme within its own epoch, used by the
% minimum-attestation filter downstream.
[epochSignGroup, ~, ~] = findgroups(signs.epoch, signs.mdc);
attestationCount = splitapply(@numel, signs.mdc, epochSignGroup);
signs.epoch_attestations = attestationCount(epochSignGroup);
signs.meets_min_attestations = signs.epoch_attestations >= minAttestationsPerEpoch;

% Flag the cells that carry the two by two design.
signs.in_design = ismember(signs.epoch, designEpochs) & ...
                  ismember(signs.script, ["hieratic", "cursive_hieroglyphic"]);

save(analysisSetFile, 'signs', 'minAttestationsPerEpoch', 'designEpochs');
fprintf('\nSaved %s  (%d rows)\n', analysisSetFile, height(signs));

%% ---- design cell report ------------------------------------------------
% The controlled comparison rests on these four cells. Print them plainly,
% because the cursive hieroglyphic sample is the binding constraint on the
% whole paper and it should be visible every time the pipeline runs.
fprintf('\nDesign cells (signs / texts / distinct graphemes):\n');
for iEpoch = 1:numel(designEpochs)
    for scriptName = ["hieratic", "cursive_hieroglyphic"]
        cellRows = signs(signs.epoch == designEpochs(iEpoch) & signs.script == scriptName, :);
        fprintf('  %-16s %-22s %6d / %4d / %4d\n', designEpochs(iEpoch), scriptName, ...
            height(cellRows), numel(unique(cellRows.text)), numel(unique(cellRows.mdc)));
    end
end

fprintf('\nShared graphemes per epoch (hieratic AND cursive hieroglyphic):\n');
for iEpoch = 1:numel(designEpochs)
    hieraticMdc = unique(signs.mdc(signs.epoch == designEpochs(iEpoch) & signs.script == "hieratic"));
    cursiveMdc  = unique(signs.mdc(signs.epoch == designEpochs(iEpoch) & signs.script == "cursive_hieroglyphic"));
    fprintf('  %-16s %4d shared of %4d cursive\n', designEpochs(iEpoch), ...
        numel(intersect(hieraticMdc, cursiveMdc)), numel(cursiveMdc));
end

%% ---- figures -----------------------------------------------------------
if saveFigures && ~exist(figureFolder, 'dir'); mkdir(figureFolder); end

epochOrder = ["Frühdynastische Zeit","Altes Reich","Erste Zwischenzeit", ...
              "Mittleres Reich","Zweite Zwischenzeit","Neues Reich", ...
              "Dritte Zwischenzeit","Spätzeit","Griechisch-römische Zeit"];
epochPresent = epochOrder(ismember(epochOrder, unique(signs.epoch)));

%% ======================================================================
%  FIG 1  Sign counts by epoch and script, log scale
% ======================================================================
% The cursive hieroglyphic series is two orders of magnitude below the
% hieratic one, so a linear axis hides it. Log scale makes the size of the
% comparison sample legible.
figure(1); clf;
set(gcf, 'Name', 'Fig 1: Sign counts by epoch and script', ...
         'Units', 'centimeters', 'Position', figurePosition);

scriptsToPlot = ["hieratic","cursive_hieroglyphic","hieroglyphic"];
countMatrix = zeros(numel(epochPresent), numel(scriptsToPlot));
for iEpoch = 1:numel(epochPresent)
    for iScript = 1:numel(scriptsToPlot)
        countMatrix(iEpoch, iScript) = ...
            sum(signs.epoch == epochPresent(iEpoch) & signs.script == scriptsToPlot(iScript));
    end
end

barHandle = bar(countMatrix, 'grouped');
set(gca, 'XTickLabel', epochPresent, 'XTickLabelRotation', 30, 'YScale', 'log');
ylabel('signs (log scale)');
legend(barHandle, replace(scriptsToPlot, '_', ' '), 'Location', 'northwest');
title('Sign counts by epoch and script');
grid on; box off;

%% ======================================================================
%  FIG 2  Signs per text
% ======================================================================
% Shows how far the corpus is from independent sampling. A handful of
% manuscripts dominate several epochs, which is why every later CI is
% bootstrapped over texts rather than over signs.
figure(2); clf;
set(gcf, 'Name', 'Fig 2: Signs per text', ...
         'Units', 'centimeters', 'Position', figurePosition);

[textGroup, textNames] = findgroups(signs.text);
signsPerText = splitapply(@numel, signs.text, textGroup);
histogram(signsPerText, 'BinMethod', 'sqrt', 'FaceColor', [0.35 0.45 0.60]);
set(gca, 'YScale', 'log');
xlabel('signs in text'); ylabel('texts (log scale)');
title(sprintf('Signs per text (%d texts, median %d, max %d)', ...
    numel(textNames), median(signsPerText), max(signsPerText)));
grid on; box off;

%% ======================================================================
%  FIG 3  Grapheme coverage across epochs
% ======================================================================
% The diachronic analysis is restricted to graphemes attested across the
% span. This shows how many graphemes survive each possible threshold.
figure(3); clf;
set(gcf, 'Name', 'Fig 3: Grapheme coverage across epochs', ...
         'Units', 'centimeters', 'Position', figurePosition);

hieraticSigns = signs(signs.script == "hieratic", :);
uniqueMdc = unique(hieraticSigns.mdc);
epochsPerMdc = zeros(numel(uniqueMdc), 1);
for iMdc = 1:numel(uniqueMdc)
    epochsPerMdc(iMdc) = numel(unique(hieraticSigns.epoch(hieraticSigns.mdc == uniqueMdc(iMdc))));
end

survivingCount = arrayfun(@(k) sum(epochsPerMdc >= k), 1:numel(epochPresent));
plot(1:numel(epochPresent), survivingCount, 'o-', 'LineWidth', 1.5, ...
    'Color', [0.80 0.35 0.36], 'MarkerFaceColor', [0.80 0.35 0.36]);
xlabel('attested in at least this many epochs'); ylabel('graphemes');
title('Hieratic grapheme coverage across epochs');
grid on; box off;

%% ======================================================================
%  FIG 4  Genre composition by epoch
% ======================================================================
% Genre enters the paper as a predictor under explanation 2 and as a
% confound under scribal skill. Both uses need the composition visible.
figure(4); clf;
set(gcf, 'Name', 'Fig 4: Genre composition by epoch', ...
         'Units', 'centimeters', 'Position', figurePosition);

labeledSigns = signs(signs.genre ~= "" & ~ismissing(signs.genre), :);
[genreCount, genreNames] = groupcounts(labeledSigns.genre);
[~, genreOrder] = sort(genreCount, 'descend');
topGenres = genreNames(genreOrder(1:min(10, numel(genreNames))));

genreMatrix = zeros(numel(epochPresent), numel(topGenres));
for iEpoch = 1:numel(epochPresent)
    for iGenre = 1:numel(topGenres)
        genreMatrix(iEpoch, iGenre) = ...
            sum(labeledSigns.epoch == epochPresent(iEpoch) & labeledSigns.genre == topGenres(iGenre));
    end
end

bar(genreMatrix, 'stacked');
set(gca, 'XTickLabel', epochPresent, 'XTickLabelRotation', 30);
ylabel('signs');
legend(topGenres, 'Location', 'eastoutside', 'Interpreter', 'none');
title('Ten most frequent genres by epoch');
box off;

%% ======================================================================
%  FIG 5  Date coverage
% ======================================================================
% Dating midpoints, one point per sign, showing where the diachronic
% series actually has support and where it interpolates across a gap.
figure(5); clf;
set(gcf, 'Name', 'Fig 5: Date coverage', ...
         'Units', 'centimeters', 'Position', figurePosition);

histogram(signs.date(signs.script == "hieratic"), 'BinWidth', 50, ...
    'FaceColor', [0.35 0.45 0.60], 'DisplayName', 'hieratic'); hold on;
histogram(signs.date(signs.script == "cursive_hieroglyphic"), 'BinWidth', 50, ...
    'FaceColor', [0.80 0.35 0.36], 'DisplayName', 'cursive hieroglyphic');
set(gca, 'YScale', 'log');
xlabel('date (midpoint of dating range, negative BCE)'); ylabel('signs (log scale)');
legend('Location', 'northwest');
title('Date coverage by script');
grid on; box off; hold off;

%% ======================================================================
%  FIG 6  Exclusion audit
% ======================================================================
% Every count dropped before measurement, in one place, because the brief
% requires reporting them and because a surprise here means the loader is
% wrong rather than the corpus.
figure(6); clf;
set(gcf, 'Name', 'Fig 6: Exclusion audit', ...
         'Units', 'centimeters', 'Position', figurePosition);

auditNames  = [exclusionNames(:); "retained"];
auditCounts = [exclusionCounts(:); sum(keep)];
barh(auditCounts);
set(gca, 'YTick', 1:numel(auditNames), 'YTickLabel', auditNames, 'XScale', 'log');
xlabel('records (log scale)');
title(sprintf('Exclusion audit (%d raw records)', nRaw));
grid on; box off;

%% ---- save figures ------------------------------------------------------
if saveFigures
    figureNames = { ...
        1, 'quadratic_00_fig1_counts_by_epoch_script'; ...
        2, 'quadratic_00_fig2_signs_per_text'; ...
        3, 'quadratic_00_fig3_grapheme_coverage'; ...
        4, 'quadratic_00_fig4_genre_composition'; ...
        5, 'quadratic_00_fig5_date_coverage'; ...
        6, 'quadratic_00_fig6_exclusion_audit'};
    for iFigure = 1:size(figureNames, 1)
        exportgraphics(figure(figureNames{iFigure,1}), ...
            fullfile(figureFolder, [figureNames{iFigure,2} '.png']), 'Resolution', 200);
    end
    fprintf('\nWrote %d figures to %s\n', size(figureNames,1), figureFolder);
end

fprintf('\nDone. Next: signs/signs_01_extract_bounding_boxes.m\n');
