%% signs_03_metric_null_test.m
% ========================================================================
%  QUADRATIC HIERATIC PIPELINE - SIGNS STEP 3:  the gate on A
% ========================================================================
% Runs the affordance measure against synthetic inventories whose quadrat
% affordance is known by construction, and reports whether A separates
% them. Nothing downstream is meaningful until this passes.
%
% WHY THIS RUNS BEFORE A IS COMPUTED ON REAL DATA
% Section 5 of the brief names the serious alternative explanation: that
% hieratic sign proportions are regular because of stroke economy, the
% reed pen, and the comfortable extents of the hand, with no relation to
% quadrats. Under that account the affordance was never quadrat specific
% and its persistence is unremarkable.
%
% Discriminating between the two requires that A measure combinability
% rather than regularity. Generic motor economy predicts low variance in
% sign size. It does not predict modes at simple fractions, and it does
% not predict that the inventory contains the complementary pairs needed
% to fill a square. So the test is:
%
%   A must score the 'compact' inventory LOW while it scores the
%   'quadratic' inventory HIGH. If it cannot, the paper's central claim is
%   not testable and the metric has to be rebuilt.
%
% The measure has two parts and they are reported separately, because they
% fail differently. Slot fit is a regularity measure and the compact null
% is expected to do moderately well on it. Complementarity is the part
% that must reject the null, and the gate below is set on it.
%
% EXPECTED CONSOLE OUTPUT (verified against an independent reimplementation
% of the same construction, 500 graphemes, noise 0.06, tolerance 0.12):
%   kind          median residual   complementarity
%   quadratic               0.05              0.95
%   compact                 0.22              0.03
%   uniform                 0.24              0.33
%   onlyhalves              0.05              0.96
%   nopartners              0.16              0.44
%   gate: PASS
%   usable tolerance ceiling: about 0.18
%
% Note the two informative middle cases. 'onlyhalves' scores high, which is
% correct, since an inventory of half-height signs does tile by stacking.
% 'nopartners' scores near 0.44 on the strength of its full-height signs
% alone, with no pairing route available, which is what a partly usable
% inventory looks like. Real hieratic should land between the null and the
% positive control, and where it lands is the result.
%
% Requires: quadrat_slots.m, slot_fit_residuals.m, complementarity_index.m,
%           synthetic_inventory.m   (all in this folder)
% Writes:   nothing. This script is a check.

clc; close all;
set(groot, 'defaultAxesFontName', 'Times New Roman');

%% ---- paths -------------------------------------------------------------
signsRoot = fileparts(mfilename('fullpath'));
quadRoot  = fileparts(signsRoot);
repoRoot  = fileparts(quadRoot);
addpath(quadRoot, signsRoot, fullfile(quadRoot,'layout'));

%% ---- knobs -------------------------------------------------------------
% Inventory sizes are set near the real grapheme count rather than near the
% token count, because A is an inventory-level measure over graphemes.
nGraphemes    = 500;
noiseLevel    = 0.06;
randomSeed    = 7;

% Tolerance sweep. A single value invites the objection that the result is
% an artifact of the threshold, so the gate is evaluated across a range and
% the separation has to hold over most of it.
toleranceSweep = 0.04:0.01:0.30;
gateTolerance  = 0.12;     % the value reported as primary

% Gate thresholds. These are deliberately wide, since the point is to
% catch a broken measure rather than to tune one.
minQuadraticIndex = 0.80;   % 'quadratic' must score at least this
maxCompactIndex   = 0.20;   % 'compact' must score at most this

inventoryKinds = ["quadratic", "compact", "uniform", "onlyhalves", "nopartners"];
kindColors = [ ...
    0.25 0.50 0.35;   % quadratic, the positive control
    0.80 0.35 0.36;   % compact, the null that must be rejected
    0.55 0.55 0.55;   % uniform, the floor
    0.35 0.45 0.60;   % onlyhalves, degenerate but genuinely tiling
    0.65 0.50 0.25];  % nopartners, regular without complementarity

saveFigures    = true;
figureFolder   = fullfile(repoRoot, 'figures', 'quadratic');
figurePosition = [1 1 20 12]*2;

%% ---- build the inventories --------------------------------------------
slots = quadrat_slots();
fprintf('Canonical slots:\n');
disp(slots);

inventories = cell(numel(inventoryKinds), 1);
for iKind = 1:numel(inventoryKinds)
    inventories{iKind} = synthetic_inventory(inventoryKinds(iKind), nGraphemes, ...
        'Noise', noiseLevel, 'Seed', randomSeed + iKind);
end

%% ---- score each inventory at the primary tolerance ---------------------
results = table;
results.kind             = inventoryKinds(:);
results.median_residual  = nan(numel(inventoryKinds), 1);
results.mean_residual    = nan(numel(inventoryKinds), 1);
results.complementarity  = nan(numel(inventoryKinds), 1);
results.pct_good_fit     = nan(numel(inventoryKinds), 1);

residualsByKind = cell(numel(inventoryKinds), 1);

for iKind = 1:numel(inventoryKinds)
    inventory = inventories{iKind};

    residual = slot_fit_residuals(inventory.w, inventory.h, slots);
    residualsByKind{iKind} = residual;

    [~, complementarity, details] = complementarity_index( ...
        inventory.w, inventory.h, 'Tolerance', gateTolerance);

    results.median_residual(iKind) = median(residual, 'omitnan');
    results.mean_residual(iKind)   = mean(residual, 'omitnan');
    results.complementarity(iKind) = complementarity;
    results.pct_good_fit(iKind)    = 100 * mean(residual <= gateTolerance, 'omitnan');

    fprintf('\n%s\n', upper(inventoryKinds(iKind)));
    fprintf('  median slot-fit residual   %.3f\n', results.median_residual(iKind));
    fprintf('  within tolerance           %.1f%%\n', results.pct_good_fit(iKind));
    fprintf('  complementarity index      %.3f\n', complementarity);
    fprintf('  routes: solo %d, stacked %d, side by side %d, quartered %d\n', ...
        details.n_solo, details.n_stacked, details.n_side_by_side, details.n_quartered);
end

disp(' ');
disp('Summary at the primary tolerance:');
disp(results);

%% ---- the gate ----------------------------------------------------------
quadraticIndex = results.complementarity(results.kind == "quadratic");
compactIndex   = results.complementarity(results.kind == "compact");

gatePassed = quadraticIndex >= minQuadraticIndex && compactIndex <= maxCompactIndex;

fprintf('\n========================================================\n');
fprintf('GATE: does A separate quadrat affordance from compactness?\n');
fprintf('  quadratic inventory  %.3f  (needs >= %.2f)\n', quadraticIndex, minQuadraticIndex);
fprintf('  compact inventory    %.3f  (needs <= %.2f)\n', compactIndex, maxCompactIndex);
if gatePassed
    fprintf('  RESULT: PASS. Proceed to signs_04.\n');
else
    fprintf('  RESULT: FAIL. Rebuild the metric before computing A on real data.\n');
    fprintf('  A failure here is a statement about the measure, not about hieratic.\n');
end
fprintf('========================================================\n');

%% ---- tolerance sweep ---------------------------------------------------
% Separation has to survive the choice of tolerance. If the two curves
% cross anywhere inside a defensible range, the primary value is doing the
% work rather than the geometry.
sweepIndex = nan(numel(toleranceSweep), numel(inventoryKinds));
for iTolerance = 1:numel(toleranceSweep)
    for iKind = 1:numel(inventoryKinds)
        inventory = inventories{iKind};
        [~, sweepIndex(iTolerance, iKind)] = complementarity_index( ...
            inventory.w, inventory.h, 'Tolerance', toleranceSweep(iTolerance));
    end
end

quadraticColumn = find(inventoryKinds == "quadratic");
compactColumn   = find(inventoryKinds == "compact");
separationMargin = sweepIndex(:, quadraticColumn) - sweepIndex(:, compactColumn);

fprintf('\nTolerance sweep from %.2f to %.2f:\n', toleranceSweep(1), toleranceSweep(end));
fprintf('  peak separation %.3f at tolerance %.2f\n', ...
    max(separationMargin), toleranceSweep(find(separationMargin == max(separationMargin), 1)));

% The largest tolerance at which the two are still clearly apart. Above it
% the compact null starts to satisfy the quarter route and the measure
% stops discriminating, so this is the ceiling on the one free parameter
% and it belongs in the methods section.
usableCeiling = toleranceSweep(find(separationMargin > 0.5, 1, 'last'));
if isempty(usableCeiling)
    fprintf('  no tolerance in the swept range separates the two by 0.5\n');
else
    fprintf('  usable tolerance ceiling: %.2f  (above it the null starts to pass)\n', ...
        usableCeiling);
    if gateTolerance > usableCeiling
        fprintf('  WARNING: the primary tolerance sits above that ceiling.\n');
    end
end

%% ---- figures -----------------------------------------------------------
if saveFigures && ~exist(figureFolder, 'dir'); mkdir(figureFolder); end

%% ======================================================================
%  FIG 31  The synthetic inventories in width and height
% ======================================================================
% What each null actually looks like, with the canonical slots overlaid.
% The compact inventory should be visibly tight and visibly off-slot.
figure(31); clf;
set(gcf, 'Name', 'Fig 31: Synthetic inventories', ...
         'Units', 'centimeters', 'Position', figurePosition);

for iKind = 1:numel(inventoryKinds)
    inventory = inventories{iKind};
    scatter(inventory.w, inventory.h, 14, kindColors(iKind,:), 'filled', ...
        'MarkerFaceAlpha', 0.35, 'DisplayName', replace(inventoryKinds(iKind), '_', ' '));
    hold on;
end
plot(slots.w, slots.h, 'kp', 'MarkerSize', 16, 'MarkerFaceColor', 'k', ...
    'DisplayName', 'canonical slots');
for iSlot = 1:height(slots)
    text(slots.w(iSlot) + 0.03, slots.h(iSlot) + 0.04, slots.name(iSlot), ...
        'Interpreter', 'none', 'FontSize', 9);
end
axis equal; xlim([0 1.4]); ylim([0 1.4]);
xlabel('normalized width'); ylabel('normalized height');
legend('Location', 'southeast');
title('Synthetic inventories against the canonical quadrat slots');
grid on; box off; hold off;

%% ======================================================================
%  FIG 32  Slot-fit residual distributions
% ======================================================================
% The regularity half of A. The compact null is expected to do reasonably
% well here, which is precisely why this figure cannot carry the argument
% on its own.
figure(32); clf;
set(gcf, 'Name', 'Fig 32: Slot-fit residuals by inventory', ...
         'Units', 'centimeters', 'Position', figurePosition);

residualEdges = linspace(0, 0.8, 60);
for iKind = 1:numel(inventoryKinds)
    histogram(residualsByKind{iKind}, residualEdges, 'Normalization', 'pdf', ...
        'EdgeColor', 'none', 'FaceColor', kindColors(iKind,:), 'FaceAlpha', 0.55, ...
        'DisplayName', replace(inventoryKinds(iKind), '_', ' '));
    hold on;
end
xline(gateTolerance, 'k--', 'tolerance', 'LineWidth', 1.2, 'HandleVisibility', 'off');
xlabel('distance to nearest canonical slot'); ylabel('density');
legend('Location', 'northeast');
title('Slot fit measures regularity, so it does not reject the null alone');
grid on; box off; hold off;

%% ======================================================================
%  FIG 33  Complementarity index, the gate
% ======================================================================
% The half of A that has to reject the compact null. The gap between the
% green and the red bar is the paper's claim being testable.
figure(33); clf;
set(gcf, 'Name', 'Fig 33: Complementarity index by inventory', ...
         'Units', 'centimeters', 'Position', figurePosition);

barHandle = bar(results.complementarity, 'FaceColor', 'flat');
barHandle.CData = kindColors;
set(gca, 'XTickLabel', replace(inventoryKinds, '_', ' '), 'XTickLabelRotation', 20);
yline(minQuadraticIndex, 'k--', 'positive control floor', 'LineWidth', 1.2);
yline(maxCompactIndex,   'k:',  'null ceiling', 'LineWidth', 1.2);
ylim([0 1.05]); ylabel('complementarity index');
title(sprintf('Complementarity at tolerance %.2f (gate: %s)', ...
    gateTolerance, string(gatePassed)));
grid on; box off;

%% ======================================================================
%  FIG 34  Tolerance sweep
% ======================================================================
% Separation as a function of the one free parameter. Curves that cross
% mean the gate depends on the threshold rather than on the geometry.
figure(34); clf;
set(gcf, 'Name', 'Fig 34: Tolerance sweep', ...
         'Units', 'centimeters', 'Position', figurePosition);

for iKind = 1:numel(inventoryKinds)
    plot(toleranceSweep, sweepIndex(:, iKind), '-', 'LineWidth', 1.8, ...
        'Color', kindColors(iKind,:), ...
        'DisplayName', replace(inventoryKinds(iKind), '_', ' '));
    hold on;
end
xline(gateTolerance, 'k--', 'primary', 'HandleVisibility', 'off');
xlabel('tolerance (quadrat sides)'); ylabel('complementarity index');
ylim([0 1.05]);
legend('Location', 'southeast');
title('Complementarity across the tolerance range');
grid on; box off; hold off;

%% ======================================================================
%  FIG 35  Separation margin
% ======================================================================
% The single number the gate rests on, plotted against tolerance. It has
% to stay well above zero across the range.
figure(35); clf;
set(gcf, 'Name', 'Fig 35: Separation margin', ...
         'Units', 'centimeters', 'Position', figurePosition);

plot(toleranceSweep, separationMargin, 'k-', 'LineWidth', 2); hold on;
yline(0, 'r--', 'no separation', 'LineWidth', 1.2);
area(toleranceSweep, separationMargin, 'FaceColor', [0.25 0.50 0.35], ...
    'FaceAlpha', 0.2, 'EdgeColor', 'none');
xlabel('tolerance (quadrat sides)');
ylabel('quadratic index minus compact index');
title('Separation between the positive control and the Section 5 null');
grid on; box off; hold off;

%% ---- save figures ------------------------------------------------------
if saveFigures
    figureNames = { ...
        31, 'signs_03_fig31_synthetic_inventories'; ...
        32, 'signs_03_fig32_slot_fit_residuals'; ...
        33, 'signs_03_fig33_complementarity_gate'; ...
        34, 'signs_03_fig34_tolerance_sweep'; ...
        35, 'signs_03_fig35_separation_margin'};
    for iFigure = 1:size(figureNames, 1)
        exportgraphics(figure(figureNames{iFigure,1}), ...
            fullfile(figureFolder, [figureNames{iFigure,2} '.png']), 'Resolution', 200);
    end
    fprintf('\nWrote %d figures to %s\n', size(figureNames,1), figureFolder);
end

if gatePassed
    fprintf('\nDone. Next: signs_04_affordance_by_period.m\n');
else
    fprintf('\nStop here. Fix complementarity_index.m or quadrat_slots.m first.\n');
end
