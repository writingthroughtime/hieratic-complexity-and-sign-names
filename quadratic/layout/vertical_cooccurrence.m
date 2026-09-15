function [cooccurrenceRate, result] = vertical_cooccurrence(pageImage, quadratSide, varargin)
%VERTICAL_COOCCURRENCE How often a window of width s holds stacked blobs.
%
%   [cooccurrenceRate, result] = vertical_cooccurrence(pageImage, quadratSide)
%
%   This is metric 4 from the brief and the most interpretable of the
%   four, because stacking inside a unit is what a quadrat actually is. A
%   reader who distrusts the spectral argument will accept this one.
%
%   pageImage    binary page image, true where there is ink
%   quadratSide  s in pixels, estimated independently of sign positions
%
%   cooccurrenceRate  fraction of occupied windows holding two or more
%                     vertically separated ink blobs
%   result            struct with the per-window counts and window edges
%
%   Name-value options:
%     'MinGap'     vertical separation, in pixels, needed before two
%                  blobs count as separate rather than as one form with a
%                  gap in it. Default is a tenth of s.
%     'MinInk'     minimum ink pixels for a window to count as occupied,
%                  as a fraction of window area. Default 0.005.
%     'Overlap'    fraction of s that consecutive windows overlap.
%                  Default 0.5, which reduces sensitivity to where the
%                  window grid happens to start.
%
%   See also INK_PROFILE, PROFILE_PERIODICITY.

    parser = inputParser;
    parser.addParameter('MinGap', [], @(v) isempty(v) || isnumeric(v));
    parser.addParameter('MinInk', 0.005, @(v) isnumeric(v) && isscalar(v));
    parser.addParameter('Overlap', 0.5, @(v) isnumeric(v) && isscalar(v) && v >= 0 && v < 1);
    parser.parse(varargin{:});

    minGap = parser.Results.MinGap;
    if isempty(minGap)
        minGap = max(1, round(quadratSide / 10));
    end

    if ~islogical(pageImage)
        pageImage = pageImage > 0;
    end

    [nRows, nCols] = size(pageImage);
    windowStep = max(1, round(quadratSide * (1 - parser.Results.Overlap)));
    windowStarts = 1:windowStep:max(1, nCols - round(quadratSide) + 1);

    blobsPerWindow = nan(numel(windowStarts), 1);
    isOccupied = false(numel(windowStarts), 1);

    for iWindow = 1:numel(windowStarts)

        windowStart = windowStarts(iWindow);
        windowEnd = min(nCols, windowStart + round(quadratSide) - 1);
        windowImage = pageImage(:, windowStart:windowEnd);

        inkFraction = nnz(windowImage) / numel(windowImage);
        isOccupied(iWindow) = inkFraction >= parser.Results.MinInk;
        if ~isOccupied(iWindow)
            blobsPerWindow(iWindow) = 0;
            continue
        end

        % Collapse the window to a vertical occupancy profile, then count
        % runs of ink separated by gaps of at least minGap. This counts
        % vertical grouping rather than connected components, which is
        % what the quadrat question is about.
        rowOccupied = any(windowImage, 2);
        runStarts = find(diff([false; rowOccupied]) == 1);
        runEnds   = find(diff([rowOccupied; false]) == -1);

        if numel(runStarts) <= 1
            blobsPerWindow(iWindow) = numel(runStarts);
            continue
        end

        gapSizes = runStarts(2:end) - runEnds(1:end-1) - 1;
        blobsPerWindow(iWindow) = 1 + sum(gapSizes >= minGap);
    end

    occupiedWindows = blobsPerWindow(isOccupied);
    if isempty(occupiedWindows)
        cooccurrenceRate = NaN;
    else
        cooccurrenceRate = mean(occupiedWindows >= 2);
    end

    result = struct;
    result.window_starts   = windowStarts(:);
    result.blobs_per_window = blobsPerWindow;
    result.is_occupied     = isOccupied;
    result.n_occupied      = sum(isOccupied);
    result.mean_blobs      = mean(occupiedWindows);
    result.min_gap         = minGap;
end
