function [residual, slotIndex, slotName] = slot_fit_residuals(w, h, slots, varargin)
%SLOT_FIT_RESIDUALS Distance from each sign to its best-fitting quadrat slot.
%
%   [residual, slotIndex, slotName] = slot_fit_residuals(w, h, slots)
%   [...] = slot_fit_residuals(w, h, slots, 'Space', 'log')
%
%   w, h      n-by-1 normalized sign width and height, in quadrat sides
%   slots     table from quadrat_slots()
%
%   residual  n-by-1 distance from the sign to the nearest slot
%   slotIndex n-by-1 row index into slots of the nearest slot
%   slotName  n-by-1 string, the nearest slot's name
%
%   Low residuals across an inventory mean the proportions available in
%   that inventory are the ones quadrat composition requires. Inventory
%   level A is the distribution of these residuals, so this function is
%   the measurement and the scripts only summarize it.
%
%   Name-value options:
%     'Space'  'linear' (default) or 'log'
%              In log space the distance is computed on log2(w) and
%              log2(h), which makes a sign that is half the target size
%              count the same as one that is double it. Linear space
%              penalizes oversize signs more heavily. Report both, since
%              a result that holds only in one is a result about the
%              distance definition.
%
%   See also QUADRAT_SLOTS, COMPLEMENTARITY_INDEX.

    parser = inputParser;
    parser.addParameter('Space', 'linear', @(v) any(strcmpi(v, {'linear','log'})));
    parser.parse(varargin{:});
    useLogSpace = strcmpi(parser.Results.Space, 'log');

    w = w(:);
    h = h(:);

    if numel(w) ~= numel(h)
        error('slot_fit_residuals:SizeMismatch', 'w and h must be the same length.');
    end

    nSigns = numel(w);
    nSlots = height(slots);

    if useLogSpace
        signCoordinates = [log2(w), log2(h)];
        slotCoordinates = [log2(slots.w), log2(slots.h)];
    else
        signCoordinates = [w, h];
        slotCoordinates = [slots.w, slots.h];
    end

    distanceToSlots = nan(nSigns, nSlots);
    for iSlot = 1:nSlots
        offset = signCoordinates - slotCoordinates(iSlot, :);
        distanceToSlots(:, iSlot) = sqrt(sum(offset.^2, 2));
    end

    [residual, slotIndex] = min(distanceToSlots, [], 2);

    % A sign with a missing dimension gets no slot rather than slot one.
    invalidRows = ~isfinite(w) | ~isfinite(h);
    residual(invalidRows)  = NaN;
    slotIndex(invalidRows) = NaN;

    slotName = strings(nSigns, 1);
    slotName(~invalidRows) = slots.name(slotIndex(~invalidRows));
end
