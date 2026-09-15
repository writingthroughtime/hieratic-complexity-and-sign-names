function [x, w] = gauss_legendre(n)
%% Gauss-Legendre nodes and weights on [-1, 1] by the Golub-Welsch method
% Usage:
%   [x, w] = gauss_legendre(n)
% Returns row vectors x (nodes) and w (weights, summing to 2).

k = 1:n-1;
beta = k ./ sqrt(4 * k.^2 - 1);
J = diag(beta, 1) + diag(beta, -1);
[V, D] = eig(J);
[x, order] = sort(diag(D)');
w = 2 * V(1, order).^2;

end
