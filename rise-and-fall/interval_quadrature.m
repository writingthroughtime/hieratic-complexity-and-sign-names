function [tq, wq] = interval_quadrature(a, b, nNodes)
%% Quadrature nodes and weights for averaging a function over date intervals
% Usage:
%   [tq, wq] = interval_quadrature(a, b, nNodes)
%
% Inputs:
%   a, b     column vectors of interval endpoints, one row per text
%   nNodes   Gauss-Legendre nodes per interval
%
% Outputs:
%   tq       nTexts x nNodes matrix of years at which to evaluate
%   wq       nTexts x nNodes matrix of weights, each row summing to 1
%
% For a function f, sum(f(tq) .* wq, 2) is the average of f over each
% interval, which is the expected value of f under a uniform date prior on
% the interval. Intervals of zero width return the endpoint with weight 1.

[x, w] = gauss_legendre(nNodes);
half = (b - a) / 2;
mid = (a + b) / 2;
tq = mid + half * x;
wq = repmat(w / 2, numel(a), 1);

end
