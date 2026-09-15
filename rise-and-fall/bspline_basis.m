function B = bspline_basis(x, nBasis, degree, xRange)
%% B-spline basis with equally spaced knots, by the Cox-de Boor recursion
% Usage:
%   B = bspline_basis(x, nBasis, degree, xRange)
%
% Inputs:
%   x        evaluation points (any shape, treated as a column)
%   nBasis   number of basis functions
%   degree   polynomial degree (3 = cubic)
%   xRange   [lo hi], the range the basis spans
%
% Output:
%   B        numel(x) x nBasis matrix, each row summing to 1 inside xRange
%
% Points outside xRange get all-zero rows. The knot sequence extends
% "degree" knots beyond each end of the range so that the basis is complete
% up to the boundaries, which is the usual construction for P-splines
% (Eilers and Marx 1996).

x = x(:);
nInner = nBasis - degree + 1;					% knots spanning [lo, hi]
dx = (xRange(2) - xRange(1)) / (nInner - 1);
knots = xRange(1) + dx * ((-degree):(nInner - 1 + degree));
nK = numel(knots);

% Degree 0: indicator of each knot interval, right end closed at hi
B = zeros(numel(x), nK - 1);
for j = 1:nK - 1
	B(:, j) = x >= knots(j) & x < knots(j + 1);
end
atEnd = x == xRange(2);
B(atEnd, :) = 0;
B(atEnd, nK - degree - 1) = 1;

% Raise the degree
for d = 1:degree
	Bn = zeros(numel(x), nK - d - 1);
	for j = 1:nK - d - 1
		left = (x - knots(j)) / (knots(j + d) - knots(j)) .* B(:, j);
		right = (knots(j + d + 1) - x) / (knots(j + d + 1) - knots(j + 1)) .* B(:, j + 1);
		Bn(:, j) = left + right;
	end
	B = Bn;
end

end
