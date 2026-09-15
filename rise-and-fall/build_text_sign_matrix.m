function [C, N, a, b, mdc, textID, textMid] = build_text_sign_matrix(tla)
%% Text x grapheme count matrix from the long TLA table
% Usage:
%   [C, N, a, b, mdc, textID, textMid] = build_text_sign_matrix(tla)
%
% Inputs:
%   tla      long table from load_tla_text_counts
%
% Outputs:
%   C        sparse nTexts x nSigns matrix of token counts
%   N        nTexts x 1 total tokens per text
%   a, b     nTexts x 1 dateNotBefore and dateNotAfter per text
%   mdc      nSigns x 1 string array of MdC keys (sorted)
%   textID   nTexts x 1 string array of TLA text URLs
%   textMid  nTexts x 1 midpoint of each text's date interval
%
% Keys containing "?" are not signs and are dropped before building C.

tla = tla(~contains(tla.mdc, "?"), :);

[textID, ~, textIdx] = unique(tla.textID, 'stable');
[mdc, ~, signIdx] = unique(tla.mdc);

C = sparse(textIdx, signIdx, tla.count, numel(textID), numel(mdc));
N = full(sum(C, 2));

[~, firstRow] = unique(textIdx, 'first');
a = tla.dateNotBefore(firstRow);
b = tla.dateNotAfter(firstRow);
textMid = (a + b) / 2;

end
