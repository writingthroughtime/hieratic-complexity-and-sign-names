function [x, f, history] = lbfgs_minimize(fun, x0, maxIter, tol, memory, verbose)
%% Limited-memory BFGS with a backtracking Armijo line search
% Usage:
%   [x, f, history] = lbfgs_minimize(fun, x0, maxIter, tol, memory, verbose)
%
% Inputs:
%   fun       handle returning [f, g] (objective and gradient) for a column x
%   x0        starting point
%   maxIter   iteration cap (default 500)
%   tol       relative change in f, or max abs gradient, that stops (default 1e-8)
%   memory    number of correction pairs kept (default 10)
%   verbose   print progress every 25 iterations (default false)
%
% Outputs:
%   x, f      minimizer and its objective value
%   history   objective per iteration
%
% Toolbox-free stand-in for fminunc with a supplied gradient.

if nargin < 3 || isempty(maxIter), maxIter = 500; end
if nargin < 4 || isempty(tol), tol = 1e-8; end
if nargin < 5 || isempty(memory), memory = 10; end
if nargin < 6, verbose = false; end

x = x0(:);
[f, g] = fun(x);
S = zeros(numel(x), 0);
Y = zeros(numel(x), 0);
history = zeros(maxIter, 1);

for it = 1:maxIter
	% Two-loop recursion for the search direction
	q = g;
	nPairs = size(S, 2);
	alpha = zeros(nPairs, 1);
	rho = zeros(nPairs, 1);
	for i = nPairs:-1:1
		rho(i) = 1 / (Y(:, i)' * S(:, i));
		alpha(i) = rho(i) * (S(:, i)' * q);
		q = q - alpha(i) * Y(:, i);
	end
	if nPairs == 0
		r = q / max(norm(g), 1);
	else
		r = q * (S(:, end)' * Y(:, end)) / (Y(:, end)' * Y(:, end));
	end
	for i = 1:nPairs
		beta = rho(i) * (Y(:, i)' * r);
		r = r + S(:, i) * (alpha(i) - beta);
	end
	d = -r;

	gd = g' * d;
	if gd >= 0
		d = -g;
		gd = g' * d;
	end

	% Backtracking line search on the Armijo condition
	step = 1;
	while true
		xn = x + step * d;
		[fn, gn] = fun(xn);
		if fn <= f + 1e-4 * step * gd || step < 1e-12
			break
		end
		step = step / 2;
	end

	sVec = xn - x;
	yVec = gn - g;
	if sVec' * yVec > 1e-12
		S = [S sVec];
		Y = [Y yVec];
		if size(S, 2) > memory
			S(:, 1) = [];
			Y(:, 1) = [];
		end
	end

	relChange = abs(f - fn) / max(1, abs(f));
	x = xn; f = fn; g = gn;
	history(it) = f;

	if verbose && mod(it, 25) == 0
		fprintf('    iter %4i  f = %.6g  |g| = %.3g\n', it, f, norm(g, inf));
	end
	if relChange < tol || norm(g, inf) < tol
		break
	end
end
history = history(1:it);

end
