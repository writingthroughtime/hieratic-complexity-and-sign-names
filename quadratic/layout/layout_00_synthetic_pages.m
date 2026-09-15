%% layout_00_synthetic_pages.m
% ========================================================================
%  QUADRATIC HIERATIC PIPELINE - LAYOUT STEP 0:  synthetic page material
% ========================================================================
% Generates artificial pages whose layout quadraticness is known by
% construction, so that the four L metrics can be calibrated before any
% real plate is binarized.
%
% WHY SYNTHETIC PAGES COME FIRST
% The brief calls the L metric the operational crux and requires that L
% come out high for hieroglyphic writing, on the grounds that a metric
% failing that test is wrong rather than the history being surprising.
% Real hieroglyphic plates are not in the repository yet, and acquiring
% and binarizing them is the expensive part of the schedule. Synthetic
% pages give the same calibration now, at no data cost, and they give
% something the real plates cannot: the true value of s, so that a metric
% can be checked for recovering it rather than only for ranking pages.
%
% When real material arrives, these pages stay in the pipeline as unit
% tests. A change to a metric that breaks the synthetic calibration is a
% regression regardless of what it does to the real series.
%
% PAGE TYPES
%   strict_quadrat   signs grouped into square units on a grid, with
%                    vertical stacking inside units. L must be high.
%   running_line     signs of the same inventory placed along a line with
%                    even spacing and no grouping. L must be low. This is
%                    the hypothesized late hieratic case.
%   loose_quadrat    grouping present but with jitter in unit position
%                    and occasional unit skipping. The intermediate case,
%                    included because the real series is expected to live
%                    between the two extremes rather than at either.
%   columns          strict quadrats running down columns rather than
%                    along lines, to exercise the vertical writing axis.
%
% Requires: nothing. Generates its own data.
% Writes:   quadratic/layout/layout_synthetic_pages.mat

clc; close all;
set(groot, 'defaultAxesFontName', 'Times New Roman');

%% ---- paths -------------------------------------------------------------
layoutRoot = fileparts(mfilename('fullpath'));
quadRoot   = fileparts(layoutRoot);
repoRoot   = fileparts(quadRoot);
addpath(quadRoot, fullfile(quadRoot,'signs'), layoutRoot);

syntheticPagesFile = fullfile(layoutRoot, 'layout_synthetic_pages.mat');

%% ---- knobs -------------------------------------------------------------
quadratSide     = 60;      % true s in pixels, the value metrics must recover
nUnitsPerLine   = 14;      % quadrats or sign slots per line
nLines          = 8;
lineGap         = 18;      % blank pixels between lines
marginPixels    = 30;

strokeThickness = 3;
signInset       = 0.12;    % fraction of a slot left blank around a sign
positionJitter  = 0.10;    % jitter as a fraction of s, loose_quadrat only
skipProbability = 0.15;    % chance a loose unit holds one sign, not a group

randomSeed      = 5;

pageTypes = ["strict_quadrat", "running_line", "loose_quadrat", "columns"];

saveFigures    = true;
figureFolder   = fullfile(repoRoot, 'figures', 'quadratic');
figurePosition = [1 1 24 14]*2;

%% ---- generate ----------------------------------------------------------
rng(randomSeed);

pages = struct([]);

for iType = 1:numel(pageTypes)

    pageType = pageTypes(iType);
    isColumnPage = pageType == "columns";

    if isColumnPage
        pageWidth  = 2*marginPixels + nLines*(quadratSide + lineGap);
        pageHeight = 2*marginPixels + nUnitsPerLine*quadratSide;
    else
        pageWidth  = 2*marginPixels + nUnitsPerLine*quadratSide;
        pageHeight = 2*marginPixels + nLines*(quadratSide + lineGap);
    end

    pageImage = false(pageHeight, pageWidth);
    groupBoundaries = [];

    for iLine = 1:nLines
        for iUnit = 1:nUnitsPerLine

            % Unit origin along and across the writing axis.
            if isColumnPage
                acrossOrigin = marginPixels + (iLine-1)*(quadratSide + lineGap);
                alongOrigin  = marginPixels + (iUnit-1)*quadratSide;
            else
                alongOrigin  = marginPixels + (iUnit-1)*quadratSide;
                acrossOrigin = marginPixels + (iLine-1)*(quadratSide + lineGap);
            end

            switch pageType

                case "strict_quadrat"
                    unitOffset = 0;
                    stackCount = randi([1 3]);

                case "loose_quadrat"
                    unitOffset = round(positionJitter * quadratSide * randn);
                    if rand < skipProbability
                        stackCount = 1;
                    else
                        stackCount = randi([2 3]);
                    end

                case "running_line"
                    % Signs placed at even spacing with no grouping. The
                    % spacing is deliberately not a divisor of s, so any
                    % periodicity a metric reports at s is spurious.
                    unitOffset = round(0.37 * quadratSide * (iUnit - 1));
                    stackCount = 1;

                case "columns"
                    unitOffset = 0;
                    stackCount = randi([1 3]);
            end

            alongStart = alongOrigin + unitOffset;
            if isColumnPage
                rowStart = alongStart;
                colStart = acrossOrigin;
            else
                rowStart = acrossOrigin;
                colStart = alongStart;
            end

            % Draw stackCount boxes stacked across the writing axis,
            % which is what makes a quadrat a quadrat.
            for iStack = 1:stackCount

                slotExtent = quadratSide / stackCount;
                inset = round(signInset * slotExtent);

                if isColumnPage
                    % Stacking inside a column unit runs left to right.
                    boxRows = round(rowStart + inset) : round(rowStart + quadratSide - inset);
                    stackOffset = (iStack-1) * slotExtent;
                    boxCols = round(colStart + stackOffset + inset) : ...
                              round(colStart + stackOffset + slotExtent - inset);
                else
                    % Stacking inside a line unit runs top to bottom.
                    stackOffset = (iStack-1) * slotExtent;
                    boxRows = round(rowStart + stackOffset + inset) : ...
                              round(rowStart + stackOffset + slotExtent - inset);
                    boxCols = round(colStart + inset) : round(colStart + quadratSide - inset);
                end

                boxRows = boxRows(boxRows >= 1 & boxRows <= pageHeight);
                boxCols = boxCols(boxCols >= 1 & boxCols <= pageWidth);
                if isempty(boxRows) || isempty(boxCols); continue; end

                % An outline rather than a filled block, so that ink area
                % scales with form extent the way a written sign does.
                pageImage(boxRows(1:min(strokeThickness,end)), boxCols) = true;
                pageImage(boxRows(max(1,end-strokeThickness+1):end), boxCols) = true;
                pageImage(boxRows, boxCols(1:min(strokeThickness,end))) = true;
                pageImage(boxRows, boxCols(max(1,end-strokeThickness+1):end)) = true;
            end

            groupBoundaries(end+1,1) = alongStart; %#ok<SAGROW>
        end
    end

    pages(iType).type             = pageType;
    pages(iType).image            = pageImage;
    pages(iType).true_s           = quadratSide;
    pages(iType).writing_axis     = "horizontal";
    if isColumnPage
        pages(iType).writing_axis = "vertical";
    end
    pages(iType).group_boundaries = groupBoundaries;
    pages(iType).ink_fraction     = nnz(pageImage) / numel(pageImage);

    fprintf('%-16s %4d x %4d px, ink %.3f, true s = %d\n', ...
        pageType, pageHeight, pageWidth, pages(iType).ink_fraction, quadratSide);
end

save(syntheticPagesFile, 'pages', 'quadratSide', 'pageTypes');
fprintf('\nSaved %s\n', syntheticPagesFile);

%% ---- figures -----------------------------------------------------------
if saveFigures && ~exist(figureFolder, 'dir'); mkdir(figureFolder); end

%% ======================================================================
%  FIG 61  The synthetic pages
% ======================================================================
% Each page drawn at full size. These are what the metrics see, so a
% metric behaving oddly is diagnosed by looking here first.
for iType = 1:numel(pageTypes)
    figure(60 + iType); clf;
    set(gcf, 'Name', sprintf('Fig %d: synthetic page, %s', 60+iType, pageTypes(iType)), ...
             'Units', 'centimeters', 'Position', figurePosition);

    imshow(~pages(iType).image, 'InitialMagnification', 'fit');
    title(sprintf('%s   (true s = %d px, writing axis %s)', ...
        replace(pageTypes(iType), '_', ' '), quadratSide, pages(iType).writing_axis), ...
        'Interpreter', 'none');
end

%% ---- save figures ------------------------------------------------------
if saveFigures
    for iType = 1:numel(pageTypes)
        exportgraphics(figure(60 + iType), ...
            fullfile(figureFolder, sprintf('layout_00_fig%d_page_%s.png', ...
            60+iType, pageTypes(iType))), 'Resolution', 200);
    end
    fprintf('Wrote %d figures to %s\n', numel(pageTypes), figureFolder);
end

fprintf('\nDone. Next: layout_01_metric_calibration.m\n');
