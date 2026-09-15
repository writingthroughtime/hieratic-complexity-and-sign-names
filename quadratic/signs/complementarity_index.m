function [hasPartner, inventoryIndex, details] = complementarity_index(w, h, varargin)
%COMPLEMENTARITY_INDEX Fraction of an inventory that can tile a quadrat.
%
%   [hasPartner, inventoryIndex, details] = complementarity_index(w, h)
%   [...] = complementarity_index(w, h, 'Weights', freq, 'Tolerance', 0.12)
%
%   This is the measure that separates quadrat affordance from generic
%   compactness, and therefore the one that answers the null in Section 5
%   of the brief. An inventory of uniformly compact signs that cannot tile
%   scores low here while scoring well on any regularity measure, which is
%   the whole reason it exists.
%
%   The test is geometric rather than class based. Assigning signs to slot
%   classes and then counting class members passes any inventory with one
%   well populated class, including the compact null, because a class
%   large enough to tile with itself is assumed to tile. Here a sign
%   counts as having a partner only when the combined dimensions actually
%   reconstruct a unit square:
%
%     solo         w ~ 1 and h ~ 1, the sign fills a quadrat by itself
%     stacked      both signs have w ~ 1, and their heights sum to ~ 1
%     side by side both signs have h ~ 1, and their widths sum to ~ 1
%     quartered    at least four signs sit near (1/2, 1/2), so four tile
%
%   LEVEL OF ANALYSIS
%   A is an inventory-level measure, so w and h should be one row per
%   GRAPHEME, normally the per-grapheme median of the normalized token
%   dimensions, rather than one row per token. Passing tokens makes the
%   pairwise search quadratic in corpus size and answers a different
%   question. The calling scripts aggregate before calling this.
%
%   w, h      n-by-1 normalized grapheme width and height, in quadrat sides
%
%   hasPartner      n-by-1 logical, this grapheme can complete a quadrat
%   inventoryIndex  scalar, the weighted fraction with a partner
%   details         struct with per-route counts and the tolerance used
%
%   Name-value options:
%     'Weights'    n-by-1 nonnegative weights, normally corpus frequency.
%                  A rare grapheme should not count as a partner for a
%                  common one on equal terms. Default uniform.
%     'Tolerance'  how far a dimension or a sum may sit from the target
%                  and still count, in quadrat sides. Default 0.12.
%                  Report the index across a range of tolerances, because
%                  a result that holds at only one value is a result about
%                  the tolerance.
%     'MinQuarters' how many near-quarter graphemes are needed before the
%                  quartered route is available. Default 4.
%
%   See also QUADRAT_SLOTS, SLOT_FIT_RESIDUALS, SYNTHETIC_INVENTORY.

    parser = inputParser;
    parser.addParameter('Weights', [], @(v) isempty(v) || isnumeric(v));
    parser.addParameter('Tolerance', 0.12, @(v) isnumeric(v) && isscalar(v) && v > 0);
    parser.addParameter('MinQuarters', 4, @(v) isnumeric(v) && isscalar(v) && v >= 1);
    parser.parse(varargin{:});

    tolerance   = parser.Results.Tolerance;
    minQuarters = parser.Results.MinQuarters;

    w = w(:);
    h = h(:);
    nSigns = numel(w);

    if numel(h) ~= nSigns
        error('complementarity_index:SizeMismatch', 'w and h must be the same length.');
    end

    weights = parser.Results.Weights;
    if isempty(weights)
        weights = ones(nSigns, 1);
    end
    weights = weights(:);
    weights(~isfinite(weights) | weights < 0) = 0;

    isValid = isfinite(w) & isfinite(h);

    % Which graphemes can serve as a member of each route.
    isFullWidth  = isValid & abs(w - 1) <= tolerance;
    isFullHeight = isValid & abs(h - 1) <= tolerance;
    isQuarter    = isValid & abs(w - 0.5) <= tolerance & abs(h - 0.5) <= tolerance;

    % Route 1, solo. A full width and full height sign fills a quadrat.
    viaSolo = isFullWidth & isFullHeight;

    % Route 2, stacked. Two full width signs whose heights sum to one.
    % The search is over the full width set only, which keeps it small.
    viaStacked = false(nSigns, 1);
    fullWidthIndex = find(isFullWidth);
    if numel(fullWidthIndex) >= 2
        heightsToPair = h(fullWidthIndex);
        pairSum = heightsToPair + heightsToPair';        % every ordered pair
        pairSum(1:numel(fullWidthIndex)+1:end) = Inf;    % a sign is not its own partner
        viaStacked(fullWidthIndex) = any(abs(pairSum - 1) <= tolerance, 2);
    end

    % Route 3, side by side. Two full height signs whose widths sum to one.
    viaSideBySide = false(nSigns, 1);
    fullHeightIndex = find(isFullHeight);
    if numel(fullHeightIndex) >= 2
        widthsToPair = w(fullHeightIndex);
        pairSum = widthsToPair + widthsToPair';
        pairSum(1:numel(fullHeightIndex)+1:end) = Inf;
        viaSideBySide(fullHeightIndex) = any(abs(pairSum - 1) <= tolerance, 2);
    end

    % Route 4, quartered. Four near-quarter signs tile one quadrat.
    viaQuartered = false(nSigns, 1);
    if sum(isQuarter) >= minQuarters
        viaQuartered = isQuarter;
    end

    hasPartner = viaSolo | viaStacked | viaSideBySide | viaQuartered;

    totalWeight = sum(weights(isValid));
    if totalWeight > 0
        inventoryIndex = sum(weights(hasPartner)) / totalWeight;
    else
        inventoryIndex = NaN;
    end

    details = struct;
    details.tolerance        = tolerance;
    details.n_valid          = sum(isValid);
    details.n_solo           = sum(viaSolo);
    details.n_stacked        = sum(viaStacked);
    details.n_side_by_side   = sum(viaSideBySide);
    details.n_quartered      = sum(viaQuartered);
    details.n_has_partner    = sum(hasPartner);
    details.weight_solo         = sum(weights(viaSolo))       / max(totalWeight, eps);
    details.weight_stacked      = sum(weights(viaStacked))    / max(totalWeight, eps);
    details.weight_side_by_side = sum(weights(viaSideBySide)) / max(totalWeight, eps);
    details.weight_quartered    = sum(weights(viaQuartered))  / max(totalWeight, eps);
end
