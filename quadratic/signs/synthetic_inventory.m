function inventory = synthetic_inventory(kind, nSigns, varargin)
%SYNTHETIC_INVENTORY Generate a sign inventory with known affordance.
%
%   inventory = synthetic_inventory(kind, nSigns)
%   inventory = synthetic_inventory(kind, nSigns, 'Noise', 0.06, 'Seed', 1)
%
%   Produces normalized width and height for an artificial inventory whose
%   quadrat affordance is known by construction. These are the cases A has
%   to be able to tell apart, and signs_03_metric_null_test.m uses them as
%   the gate before A is computed on real data.
%
%   kind, one of:
%     'quadratic'  signs drawn from the canonical slot classes with noise.
%                  High affordance by construction. A must score this high
%                  or the measure is broken.
%     'compact'    signs with low variance in size and one aspect mode,
%                  none of which tile. This is the Section 5 null: stroke
%                  economy and the comfortable extents of the hand produce
%                  regular proportions without quadrat structure. A must
%                  score this low or the paper's claim is not testable.
%     'uniform'    width and height drawn uniformly. Neither regular nor
%                  tiling, included as a floor.
%     'onlyhalves' only half-height signs, so the class exists and can
%                  pair with itself. Separates the slot fit part of A,
%                  which this satisfies, from the complementarity part,
%                  which it also satisfies, and so shows what a
%                  degenerate but genuinely tiling inventory looks like.
%     'nopartners' full-height signs plus a class at an odd proportion
%                  that fits no slot. High regularity, no complementarity.
%
%   inventory  table with columns w, h, kind, class
%
%   Name-value options:
%     'Noise'  standard deviation of the multiplicative noise on each
%              dimension, as a fraction. Default 0.06.
%     'Seed'   rng seed, default 0. Set it so the gate is reproducible.
%
%   See also QUADRAT_SLOTS, COMPLEMENTARITY_INDEX, SLOT_FIT_RESIDUALS.

    parser = inputParser;
    parser.addParameter('Noise', 0.06, @(v) isnumeric(v) && isscalar(v) && v >= 0);
    parser.addParameter('Seed', 0, @(v) isnumeric(v) && isscalar(v));
    parser.parse(varargin{:});

    noiseLevel = parser.Results.Noise;
    rng(parser.Results.Seed);

    slots = quadrat_slots();

    switch lower(string(kind))

        case "quadratic"
            drawnSlot = randi(height(slots), nSigns, 1);
            w = slots.w(drawnSlot);
            h = slots.h(drawnSlot);
            className = slots.name(drawnSlot);

        case "compact"
            % One mode, tight, at a proportion that fits no slot cleanly.
            % Size variance is deliberately lower than the real inventory,
            % so this scores well on any regularity measure.
            w = 0.62 * ones(nSigns, 1);
            h = 0.68 * ones(nSigns, 1);
            className = repmat("compact", nSigns, 1);

        case "uniform"
            w = 0.1 + 0.9 * rand(nSigns, 1);
            h = 0.1 + 0.9 * rand(nSigns, 1);
            className = repmat("uniform", nSigns, 1);

        case "onlyhalves"
            w = ones(nSigns, 1);
            h = 0.5 * ones(nSigns, 1);
            className = repmat("half_height", nSigns, 1);

        case "nopartners"
            isFull = rand(nSigns, 1) < 0.5;
            w = 0.37 * ones(nSigns, 1);
            h = 0.81 * ones(nSigns, 1);
            w(isFull) = 1;
            h(isFull) = 1;
            className = repmat("odd", nSigns, 1);
            className(isFull) = "full";

        otherwise
            error('synthetic_inventory:UnknownKind', ...
                'Unknown inventory kind "%s".', string(kind));
    end

    % Multiplicative noise keeps every dimension positive and makes the
    % spread proportional to size, which is how measurement error behaves
    % on real images.
    w = w .* (1 + noiseLevel * randn(nSigns, 1));
    h = h .* (1 + noiseLevel * randn(nSigns, 1));
    w = max(w, 0.01);
    h = max(h, 0.01);

    inventory = table(w, h, repmat(string(kind), nSigns, 1), className, ...
        'VariableNames', {'w', 'h', 'kind', 'class'});
end
