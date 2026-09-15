function [concentration, result] = boundary_phase_concentration(boundaryPositions, quadratSide)
%BOUNDARY_PHASE_CONCENTRATION Concentration of blob boundaries modulo s.
%
%   [concentration, result] = boundary_phase_concentration(boundaryPositions, quadratSide)
%
%   This is metric 3 from the brief, used as a robustness check rather
%   than as a primary measure. If quadrats exist, blob boundaries
%   concentrate near multiples of s, so their phase modulo s departs from
%   uniform.
%
%   boundaryPositions  positions of sign group boundaries along the
%                      writing axis, in pixels
%   quadratSide        s in pixels, estimated independently
%
%   concentration  the resultant length R of the phases treated as angles,
%                  between 0 and 1. R near 0 means uniform phase, meaning
%                  no grid. R near 1 means boundaries land at one phase.
%   result         struct with the phases, the mean direction, and the
%                  Rayleigh test p-value against the uniform null
%
%   The Rayleigh p-value uses the standard large-sample approximation,
%   which is adequate above roughly 20 boundaries and should not be quoted
%   below that.

    boundaryPositions = boundaryPositions(:);
    boundaryPositions = boundaryPositions(isfinite(boundaryPositions));
    nBoundaries = numel(boundaryPositions);

    phase = 2 * pi * mod(boundaryPositions, quadratSide) / quadratSide;

    resultantX = mean(cos(phase));
    resultantY = mean(sin(phase));
    concentration = hypot(resultantX, resultantY);

    % Rayleigh test against uniformity.
    rayleighZ = nBoundaries * concentration^2;
    rayleighP = exp(-rayleighZ) * ...
        (1 + (2*rayleighZ - rayleighZ^2) / (4*nBoundaries) - ...
         (24*rayleighZ - 132*rayleighZ^2 + 76*rayleighZ^3 - 9*rayleighZ^4) / (288*nBoundaries^2));
    rayleighP = min(max(rayleighP, 0), 1);

    result = struct;
    result.phase          = phase;
    result.mean_direction = atan2(resultantY, resultantX);
    result.n_boundaries   = nBoundaries;
    result.rayleigh_z     = rayleighZ;
    result.rayleigh_p     = rayleighP;
end
