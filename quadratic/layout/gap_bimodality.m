function [bimodality, result] = gap_bimodality(gapSizes, varargin)
%GAP_BIMODALITY Evidence that inter-group gaps fall into two classes.
%
%   [bimodality, result] = gap_bimodality(gapSizes)
%
%   This is metric 2 from the brief. If quadrats exist, distances between
%   consecutive sign groups along the writing axis are bimodal: small gaps
%   inside a quadrat and larger gaps between quadrats. The statistic is
%   directly interpretable as grouping, which is why the brief keeps it
%   even though it is a robustness check rather than a primary measure.
%
%   ON THE DIP TEST
%   The brief specifies Hartigan's dip test. MATLAB ships no
%   implementation and this pipeline does not vendor one, so bimodality is
%   assessed here by comparing a two-component Gaussian mixture against a
%   one-component fit by BIC, plus the bimodality coefficient. Both are
%   weaker than the dip test, and the difference has to be stated in the
%   methods or a dip test has to be added before publication.
%
%   gapSizes    gaps between consecutive sign groups, in pixels
%
%   bimodality  BIC improvement of the two-component fit over the
%               one-component fit. Positive means two components are
%               preferred.
%   result      struct with both models, the bimodality coefficient, the
%               component means, and the implied within and between gap
%
%   Name-value options:
%     'Replicates'  EM restarts, default 5

    parser = inputParser;
    parser.addParameter('Replicates', 5, @(v) isnumeric(v) && isscalar(v));
    parser.parse(varargin{:});

    gapSizes = gapSizes(:);
    gapSizes = gapSizes(isfinite(gapSizes) & gapSizes >= 0);

    result = struct;
    result.n_gaps = numel(gapSizes);

    if numel(gapSizes) < 20
        bimodality = NaN;
        result.note = "too few gaps to assess bimodality";
        return
    end

    fitOptions = statset('MaxIter', 500, 'Display', 'off');
    oneComponent = fitgmdist(gapSizes, 1, 'Replicates', parser.Results.Replicates, ...
        'RegularizationValue', 1e-6, 'Options', fitOptions);
    twoComponent = fitgmdist(gapSizes, 2, 'Replicates', parser.Results.Replicates, ...
        'RegularizationValue', 1e-6, 'Options', fitOptions);

    bimodality = oneComponent.BIC - twoComponent.BIC;

    % Sample bimodality coefficient, above 5/9 conventionally taken as
    % evidence of bimodality. Reported alongside because it does not
    % depend on the mixture fit converging sensibly.
    n = numel(gapSizes);
    sampleSkewness = skewness(gapSizes);
    sampleKurtosis = kurtosis(gapSizes);
    result.bimodality_coefficient = (sampleSkewness^2 + 1) / ...
        (sampleKurtosis + 3*(n-1)^2 / ((n-2)*(n-3)));

    componentMeans = sort(twoComponent.mu(:));
    result.one_component  = oneComponent;
    result.two_component  = twoComponent;
    result.component_means = componentMeans;
    result.within_gap      = componentMeans(1);
    result.between_gap     = componentMeans(2);
    result.gap_ratio       = componentMeans(2) / max(componentMeans(1), eps);
end
