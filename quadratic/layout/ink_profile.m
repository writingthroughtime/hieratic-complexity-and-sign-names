function [profile, axisCoordinate] = ink_profile(pageImage, writingAxis, varargin)
%INK_PROFILE One-dimensional ink density along the writing axis.
%
%   [profile, axisCoordinate] = ink_profile(pageImage, writingAxis)
%   [...] = ink_profile(pageImage, writingAxis, 'Smooth', 3)
%
%   pageImage    binary or grayscale page image, ink high
%   writingAxis  'horizontal' for text in lines, where the quadrat
%                sequence runs along x, or 'vertical' for text in
%                columns, where it runs down y
%
%   profile         ink density summed across the axis perpendicular to
%                   the writing direction
%   axisCoordinate  pixel coordinate for each profile entry
%
%   Columns and horizontal lines are handled separately rather than
%   pooled, because the quadrat side s means different things in the two
%   cases: column width in columns, line height in lines. Middle Kingdom
%   literary material includes both, so this is not optional.
%
%   Name-value options:
%     'Smooth'  width of a moving average applied to the profile, in
%               pixels. Default 0, meaning no smoothing. Light smoothing
%               helps the periodicity estimate without moving the peak.
%
%   See also PROFILE_PERIODICITY, VERTICAL_COOCCURRENCE.

    parser = inputParser;
    parser.addParameter('Smooth', 0, @(v) isnumeric(v) && isscalar(v) && v >= 0);
    parser.parse(varargin{:});

    if ~ismatrix(pageImage)
        pageImage = pageImage(:,:,1);
    end
    ink = double(pageImage);
    if islogical(pageImage)
        ink = double(pageImage);
    elseif max(ink(:)) > 1
        ink = ink / max(ink(:));
    end

    switch lower(string(writingAxis))
        case "horizontal"
            profile = sum(ink, 1);      % collapse rows, index runs along x
        case "vertical"
            profile = sum(ink, 2)';     % collapse columns, index runs along y
        otherwise
            error('ink_profile:UnknownAxis', ...
                'writingAxis must be "horizontal" or "vertical".');
    end

    profile = profile(:);
    axisCoordinate = (1:numel(profile))';

    if parser.Results.Smooth > 0
        profile = movmean(profile, round(parser.Results.Smooth));
    end
end
