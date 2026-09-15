%% Add corpus-based total and epoch frequencies to sign_list
%
% Frequency is defined against the whole included corpus: a sign's
% frequency is its total count divided by the total glyph count of all
% texts, and its epoch frequency divides by the total glyph count of all
% texts dated within the epoch. The denominator never depends on which
% texts happen to contain the sign. Because corpus_data holds one row per
% (text, sign) pair, text totals repeat across rows and are deduplicated
% by textID before summing.

clear; clc

load('sign_list.mat', 'sign_list');
load('corpus_data.mat', 'corpus_data');

% FIX MdC VALUES (manual corrections)

sign_list.mdc(sign_list.mdc == "2") = "Z4A";
sign_list.mdc(sign_list.mdc == "3") = "Z2";

sign_list.mdc = replace(sign_list.mdc, ":", "-");
sign_list.mdc = replace(sign_list.mdc, "&", "-");

% Normalize MdC columns
signMdc = string(sign_list.mdc);
corpusMdc = string(corpus_data.MdC);

% Dates
corpusDate = corpus_data.dateMean;

% One entry per text: total glyph count and mean date. corpus_data has
% one row per (text, sign), so each text's total repeats across its rows
% and must be counted once.
[~, ia] = unique(string(corpus_data.textID), 'stable');
uniqueTextTotals = corpus_data.textTotal(ia);
uniqueTextDates  = corpus_data.dateMean(ia);

corpusTotal = sum(uniqueTextTotals, 'omitnan');

fprintf('Corpus: %d texts, %d total glyphs.\n', numel(ia), corpusTotal);

N = height(sign_list);

unmatchedMdc = strings(0,1);

for i = 1:N

    % Progress output every 100 iterations
    if mod(i,100) == 1 || i == N
        pct = (i / N) * 100;
        fprintf('Processing %d / %d (%.1f%%)\n', i, N, pct);
    end

    mdcMatch = corpusMdc == signMdc(i);

    if ~any(mdcMatch)
        unmatchedMdc(end+1,1) = signMdc(i);
    end

    %% Total frequency across all matching corpus data

    totalMatches = mdcMatch;

    totalCount = sum(corpus_data.count(totalMatches), 'omitnan');

    % A sign with no corpus attestations has no estimable frequency. NaN
    % here, rather than zero, keeps such signs out of the information
    % measures downstream, which require p > 0.
    if totalCount > 0 && corpusTotal > 0
        sign_list.frequency(i) = totalCount / corpusTotal;
    else
        sign_list.frequency(i) = NaN;
    end

    %% Epoch frequency

    dateMatch = corpusDate >= sign_list.epoche_startdatum(i) & ...
                corpusDate <= sign_list.epoche_enddatum(i);

    epochMatches = mdcMatch & dateMatch;

    epochCount = sum(corpus_data.count(epochMatches), 'omitnan');

    % All texts in the epoch window, whether or not they contain the sign
    epochTexts = uniqueTextDates >= sign_list.epoche_startdatum(i) & ...
                 uniqueTextDates <= sign_list.epoche_enddatum(i);
    epochCorpus = sum(uniqueTextTotals(epochTexts), 'omitnan');

    % Same rule per epoch: unattested in the epoch means NaN, not zero
    if epochCount > 0 && epochCorpus > 0
        sign_list.in_epoch_frequency(i) = epochCount / epochCorpus;
    else
        sign_list.in_epoch_frequency(i) = NaN;
    end

end

% Deduped unmatched MdC list
unmatchedMdc = unique(unmatchedMdc);
unmatchedMdc = unmatchedMdc(unmatchedMdc ~= "");

% Save updated data
save('sign_list_plus_corpus_data.mat', 'sign_list', '-v7.3');

% Save unmatched MdC list
writelines(unmatchedMdc, 'unmatched_mdc.txt');

disp('Updated frequency and in_epoch_frequency from corpus_data and saved sign_list_plus_corpus_data.mat')
fprintf('Saved %d unmatched MdC values to unmatched_mdc.txt\n', numel(unmatchedMdc));