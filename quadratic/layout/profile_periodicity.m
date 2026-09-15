function [peakPower, result] = profile_periodicity(profile, quadratSide, varargin)
%PROFILE_PERIODICITY Strength of periodicity at a given period.
%
%   [peakPower, result] = profile_periodicity(profile, quadratSide)
%   [...] = profile_periodicity(profile, quadratSide, 'Method', 'spectrum')
%
%   This is metric 1 from the brief, the cheapest of the four and the
%   right one to build first, because it needs no sign segmentation and so
%   validates against hieroglyphic before any segmentation code exists.
%
%   profile      one-dimensional ink density along the writing axis
%   quadratSide  s, the expected quadrat side in pixels, estimated
%                INDEPENDENTLY of sign positions from line spacing or
%                column width. Estimating s from the profile itself makes
%                the test circular, so this function takes s as given and
%                never searches for it.
%
%   peakPower  power at s relative to the local baseline, the metric
%   result     struct with the autocorrelation, the spectrum, the
%              baseline, and the lag or frequency grids for plotting
%
%   Name-value options:
%     'Method'        'autocorrelation' (default) or 'spectrum'
%     'BaselineBand'  half width of the band around s used to define the
%                     baseline, as a fraction of s. Default 0.5.
%     'Detrend'       remove the profile mean and linear trend first,
%                     default true. A page with uneven illumination or
%                     margins otherwise puts all its power at zero
%                     frequency.
%
%   See also INK_PROFILE, VERTICAL_COOCCURRENCE.

    parser = inputParser;
    parser.addParameter('Method', 'autocorrelation', ...
        @(v) any(strcmpi(v, {'autocorrelation','spectrum'})));
    parser.addParameter('BaselineBand', 0.5, @(v) isnumeric(v) && isscalar(v) && v > 0);
    parser.addParameter('Detrend', true, @(v) islogical(v) && isscalar(v));
    parser.parse(varargin{:});

    profile = profile(:);
    if parser.Results.Detrend
        profile = detrend(profile, 1);
    end

    nSamples = numel(profile);
    result = struct;

    % Autocorrelation route. A quadrat sequence puts a local maximum at a
    % lag of s, so the metric is how far that maximum stands above the
    % surrounding lags.
    [autocorrelation, lags] = xcorr(profile, 'coeff');
    positiveLags = lags >= 0;
    autocorrelation = autocorrelation(positiveLags);
    lags = lags(positiveLags);

    result.autocorrelation = autocorrelation;
    result.lags = lags;

    % Power spectrum route, over period rather than frequency so that the
    % axis is directly comparable to s.
    spectrum = abs(fft(profile)).^2;
    spectrum = spectrum(1:floor(nSamples/2));
    frequency = (0:floor(nSamples/2)-1)' / nSamples;
    period = [Inf; 1 ./ frequency(2:end)];

    result.spectrum = spectrum;
    result.period = period;

    switch lower(parser.Results.Method)

        case 'autocorrelation'
            signal = autocorrelation;
            coordinate = lags;

        case 'spectrum'
            signal = spectrum;
            coordinate = period;
    end

    % Value at s, and the baseline from a band around it that excludes a
    % narrow window at s itself.
    bandHalfWidth = parser.Results.BaselineBand * quadratSide;
    atPeak = abs(coordinate - quadratSide) <= max(1, 0.1 * quadratSide);
    inBaseline = abs(coordinate - quadratSide) <= bandHalfWidth & ~atPeak;

    if ~any(atPeak) || ~any(inBaseline)
        peakPower = NaN;
        result.value_at_s = NaN;
        result.baseline = NaN;
        return
    end

    valueAtS = max(signal(atPeak));
    baseline = median(signal(inBaseline));

    % Ratio rather than difference, so the metric is comparable between
    % pages with different amounts of ink.
    peakPower = valueAtS / max(baseline, eps);

    result.value_at_s = valueAtS;
    result.baseline   = baseline;
    result.method     = parser.Results.Method;
end
