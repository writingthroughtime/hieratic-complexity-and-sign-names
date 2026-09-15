function slots = quadrat_slots(varargin)
%QUADRAT_SLOTS Canonical quadrat slot proportions.
%
%   slots = quadrat_slots()
%   slots = quadrat_slots('IncludeThirds', true)
%
%   Returns a table of the proportion classes a sign can occupy inside a
%   quadrat, with width and height expressed as fractions of the quadrat
%   side. These are the targets that A, the shape affordance measure,
%   scores signs against.
%
%   Output table columns:
%     name     string, slot label
%     w        slot width as a fraction of the quadrat side
%     h        slot height as a fraction of the quadrat side
%     fills    the number of copies of this slot that tile one quadrat
%
%   Name-value options:
%     'IncludeThirds'  add the three-way stack classes (default false)
%     'Subset'         string array of slot names to keep
%
%   SOURCE OF THE PROPORTIONS
%   The classes come from the grouping grammar encoded in the Unicode
%   Egyptian Hieroglyph Format Controls block, U+13430 to U+1345F, and the
%   proposals behind it. That block encodes vertical and horizontal
%   joining and insertion as explicit operators, so a quadrat is a
%   recursive binary subdivision of a square. One subdivision gives the
%   half height and half width classes, two give the quarter class.
%
%   Using that block rather than an informal description of how quadrats
%   work gives the paper a citable definition of the expected proportions,
%   which matters because the whole argument turns on whether the
%   inventory contains these classes rather than merely being regular.
%
%   Three-way stacks are attested in practice and are reachable in the
%   grammar by nesting, so they are available behind a flag. They are off
%   by default because admitting more classes makes A easier to satisfy
%   and therefore weakens the test against the Section 5 null.
%
%   See also SLOT_FIT_RESIDUALS, COMPLEMENTARITY_INDEX.

    parser = inputParser;
    parser.addParameter('IncludeThirds', false, @(v) islogical(v) && isscalar(v));
    parser.addParameter('Subset', strings(0,1), @(v) isstring(v) || ischar(v));
    parser.parse(varargin{:});

    name  = ["full"; "half_height"; "half_width"; "quarter"];
    w     = [1;      1;             1/2;          1/2];
    h     = [1;      1/2;           1;            1/2];
    fills = [1;      2;             2;            4];

    if parser.Results.IncludeThirds
        name  = [name;  "third_height"; "third_width"];
        w     = [w;     1;              1/3];
        h     = [h;     1/3;            1];
        fills = [fills; 3;              3];
    end

    slots = table(name, w, h, fills);
    slots.aspect = slots.w ./ slots.h;

    requestedSubset = string(parser.Results.Subset);
    if ~isempty(requestedSubset)
        slots = slots(ismember(slots.name, requestedSubset), :);
    end
end
