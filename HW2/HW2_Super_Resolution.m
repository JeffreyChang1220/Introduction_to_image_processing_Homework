%% 
%% HW2 - Super Resolution
% Methods:
% 1. Nearest Neighbor
% 2. Bilinear
% 3. Bicubic
% 4. Lanczos3
% 5. NEDI 
% 6. Single-image IBP-style iterative back-projection
%
% Evaluation:
% PSNR: calculated from RGB images
% MS-SSIM: calculated from grayscale images
%%
clear; clc; close all;

%% 1. Find dataset folders
% 確認影像資料夾的位置。

% Find the folder where this MATLAB script is located
scriptFolder = fileparts(mfilename('fullpath'));

% Dataset folder
dataRoot = fullfile(scriptFolder, 'Original&result_image');

% Image folders
LR_folder  = fullfile(dataRoot, 'LR');
HR2_folder = fullfile(dataRoot, 'HR( x2)');
HR4_folder = fullfile(dataRoot, 'HR( x4)');

% Check whether all required folders exist
if ~isfolder(LR_folder) || ~isfolder(HR2_folder) || ~isfolder(HR4_folder)
    error(['Dataset folders are incomplete. Please check that ', ...
        'Original&result_image contains LR, HR( x2), and HR( x4).']);
end


%% 2. Experiment settings
% 設定這次要測試的圖片、放大倍率，以及各種方法使用的參數。
imageNames = {
    '01_Astronaut.png'
    '02_Coffee.png'
    '03_Chelsea_Cat.png'
    '04_Rocket.png'
    '05_Hubble_Deep_Field.png'
};

% 本次分別測試 2 倍與 4 倍放大。
scales = [2 4];

% The first four methods use MATLAB imresize.
methodNames = {
    'Nearest'
    'Bilinear'
    'Bicubic'
    'Lanczos3'
    'NEDI'
    'IBP'
};

% 將所有輸出結果集中存放在 Results 資料夾。
output_folder = fullfile(dataRoot, 'Results');
if ~exist(output_folder, 'dir')
    mkdir(output_folder);
end

% IBP parameters. These are practical settings for this single-image
% experiment, not parameters copied from the original multi-frame IBP paper.
ibpIterations = 15;
ibpStepSize = 0.20;

% NEDI 設定
nediWindow  = 6;        % 訓練視窗大小（偶數）
nediReg     = 1e-3;     % 正則化係數
nediFlat    = 0.02;     % 平坦區域門檻
nediShift   = true;     % 補償半個像素的座標偏移

%% 3. Prepare result tables
% Results 儲存每張圖片、每種方法的評估數值；AverageResults 則用來整理平均結果。
Results = table();
AverageResults = table();

fprintf('============================================\n');
fprintf('       HW2 Super Resolution Experiments\n');
fprintf('============================================\n');

%% 4. Run experiments
% 外層迴圈依序處理不同放大倍率，內層迴圈再逐張讀取圖片進行實驗。
for s = 1:numel(scales)

    scale = scales(s);

    if scale == 2
        HR_folder = HR2_folder;
    elseif scale == 4
        HR_folder = HR4_folder;
    else
        error('Only 2x and 4x experiments are configured.');
    end

    scaleFolder = fullfile(output_folder, sprintf('%dx', scale));
    if ~exist(scaleFolder, 'dir')
        mkdir(scaleFolder);
    end

    fprintf('\n========== %dx ==========\n', scale);

    for i = 1:numel(imageNames)

        %% 4.1 Read LR and HR images
        % LR 是低解析度輸入影像，HR 則是對應倍率的高解析度參考影像。
        LR_path = fullfile(LR_folder, imageNames{i});
        HR_path = fullfile(HR_folder, imageNames{i});

        if ~isfile(LR_path)
            error('Cannot find LR image: %s', LR_path);
        end
        if ~isfile(HR_path)
            error('Cannot find HR image: %s', HR_path);
        end

        % 讀取圖片後轉成 double 格式，讓像素值統一落在 0 到 1 之間。
        LR = im2double(imread(LR_path));
        HR = im2double(imread(HR_path));

        if size(LR, 3) ~= 3 || size(HR, 3) ~= 3
            error('This program expects RGB images: %s', imageNames{i});
        end

        expectedHeight = size(LR, 1) * scale;
        expectedWidth  = size(LR, 2) * scale;

        if size(HR, 1) ~= expectedHeight || size(HR, 2) ~= expectedWidth
            error('LR and HR dimensions do not match for %s at %dx.', ...
                imageNames{i}, scale);
        end

        [~, imageStem, ~] = fileparts(imageNames{i});
        imageOutputFolder = fullfile(scaleFolder, imageStem);

        if ~exist(imageOutputFolder, 'dir')
            mkdir(imageOutputFolder);
        end

        fprintf('\nImage: %s\n', imageNames{i});

        %% 4.2 Reconstruct using six methods
        % 將六種方法的放大結果依序存進 SRset，方便後面統一計算指標及輸出圖片。
        SRset = cell(numel(methodNames), 1);

        % Method 1: Nearest Neighbor
        SRset{1} = imresize(LR, scale, 'nearest');

        % Method 2: Bilinear
        SRset{2} = imresize(LR, scale, 'bilinear');

        % Method 3: Bicubic
        SRset{3} = imresize(LR, scale, 'bicubic');

        % Method 4: Lanczos3
        SRset{4} = imresize(LR, scale, 'lanczos3');

        % Method 5: NEDI.
        SRset{5} = nedi_color(LR, scale, nediWindow, nediReg, ...
            nediFlat, nediShift);

        % Method 6: Single-image IBP-style reconstruction.
        SRset{6} = single_image_ibp(LR, scale, ibpIterations, ...
            ibpStepSize);

        %% 4.3 Calculate metrics, save images, and print results
        % 每種方法完成放大後，都會和 HR 參考影像比較，並記錄 PSNR 與 MS-SSIM。
        for m = 1:numel(methodNames)

            SR = SRset{m};

            % Clip possible interpolation overshoot to the valid image range.
            SR = min(max(SR, 0), 1);
            SRset{m} = SR;

            if size(SR, 1) ~= size(HR, 1) || size(SR, 2) ~= size(HR, 2)
                error('%s output size does not match HR for %s.', ...
                    methodNames{m}, imageNames{i});
            end

            % PSNR 使用 RGB 三個色彩通道計算，評估重建影像與 HR 之間的像素誤差。
            % PSNR is calculated using the RGB images.
            psnrValue = psnr(SR, HR, 1);

            % MS-SSIM 在灰階影像上計算，主要比較影像亮度、對比及結構上的相似程度。

            SR_gray = rgb2gray(SR);
            HR_gray = rgb2gray(HR);
            msssimValue = multissim(SR_gray, HR_gray);

            outputName = sprintf('%s_%dx.png', methodNames{m}, scale);
            imwrite(SR, fullfile(imageOutputFolder, outputName));

            newRow = table( ...
                string(imageNames{i}), ...
                scale, ...
                string(methodNames{m}), ...
                psnrValue, ...
                msssimValue, ...
                'VariableNames', ...
                {'Image', 'Scale', 'Method', 'PSNR_dB', 'MSSSIM'});

            Results = [Results; newRow];

            fprintf('%-10s PSNR = %.4f dB, MS-SSIM = %.4f\n', ...
                methodNames{m}, psnrValue, msssimValue);
        end


    %% 4.4 Save the reconstructed-image comparison figure
    % 將 HR、LR 和六種放大結果排在同一張圖中，方便直接觀察不同方法的差異。
    
    fig = figure('Visible', 'off', 'Color', 'w', ...
        'Position', [100 100 1400 800]);
    
    tiledlayout(2, 4, 'Padding', 'compact', 'TileSpacing', 'compact');
    
    nexttile;
    imshow(HR);
    title('HR Reference');

    nexttile;
    imshow(LR);
    title(sprintf('LR Input (%d x %d)', size(LR,1), size(LR,2)));
    
    for m = 1:numel(methodNames)
        nexttile;
        imshow(SRset{m});
        title(methodNames{m});
    end
    
    sgtitle(sprintf('%s - %dx Super Resolution', imageStem, scale), ...
        'Interpreter', 'none');
    
    figureName = sprintf('%s_Comparison_%dx.png', imageStem, scale);
    exportgraphics(fig, fullfile(imageOutputFolder, figureName), ...
        'Resolution', 200);
    close(fig);


        %% 4.5 Generate and save difference images
        % 差異影像用來呈現重建結果和 HR 不一樣的位置，亮度越高代表該處像素差異越大。

        differenceMaps = cell(numel(methodNames), 1);
        sharedDiffMax = 0;

        for m = 1:numel(methodNames)
            differenceMaps{m} = mean(abs(SRset{m} - HR), 3);
            sharedDiffMax = max(sharedDiffMax, max(differenceMaps{m}(:)));
        end

        if sharedDiffMax <= 0
            sharedDiffMax = eps;
        end

        diffFig = figure('Visible', 'off', 'Color', 'w', ...
            'Position', [100 100 1400 800]);

        tiledlayout(2, 3, 'Padding', 'compact', 'TileSpacing', 'compact');

        for m = 1:numel(methodNames)
            ax = nexttile;
            imagesc(ax, differenceMaps{m}, [0 sharedDiffMax]);
            axis(ax, 'image');
            axis(ax, 'off');
            colormap(ax, gray(256));
            title(ax, methodNames{m});

            % Save each difference map using the same normalization range.
            diffOutputName = sprintf('%s_Difference_%dx.png', ...
                methodNames{m}, scale);
            normalizedDiff = differenceMaps{m} ./ sharedDiffMax;
            normalizedDiff = min(max(normalizedDiff, 0), 1);
            imwrite(normalizedDiff, ...
                fullfile(imageOutputFolder, diffOutputName));
        end

        sgtitle(sprintf('%s - %dx Absolute Difference from HR', ...
            imageStem, scale), 'Interpreter', 'none');

        differenceFigureName = sprintf( ...
            '%s_Difference_Comparison_%dx.png', imageStem, scale);
        exportgraphics(diffFig, ...
            fullfile(imageOutputFolder, differenceFigureName), ...
            'Resolution', 200);
        close(diffFig);

    end
end

%% 5. Calculate average results for each scale and method
% 將同一放大倍率、同一方法在五張測試圖片上的數值取平均，作為整體比較依據。
for s = 1:numel(scales)
    scale = scales(s);

    for m = 1:numel(methodNames)
        selectedRows = Results( ...
            Results.Scale == scale & Results.Method == string(methodNames{m}), :);

        avgPSNR = mean(selectedRows.PSNR_dB);
        avgMSSSIM = mean(selectedRows.MSSSIM);

        newAverageRow = table( ...
            scale, ...
            string(methodNames{m}), ...
            avgPSNR, ...
            avgMSSSIM, ...
            'VariableNames', ...
            {'Scale', 'Method', 'Average_PSNR_dB', 'Average_MSSSIM'});

        AverageResults = [AverageResults; newAverageRow];
    end
end

%% 6. Save result tables
% 將個別圖片的評估結果與各方法的平均結果分別存到 Excel 不同工作表，另外也保留 MAT 檔。
writetable(Results, fullfile(output_folder, 'Evaluation_Results.xlsx'), ...
    'Sheet', 'All Results');

writetable(AverageResults, fullfile(output_folder, 'Evaluation_Results.xlsx'), ...
    'Sheet', 'Average Results');

save(fullfile(output_folder, 'Evaluation_Results.mat'), ...
    'Results', 'AverageResults');

%% 7. Display summary
% 在命令視窗顯示平均評估結果，執行結束後也會印出結果資料夾的位置。
fprintf('\n============================================\n');
fprintf('             Average Results\n');
fprintf('============================================\n');
disp(AverageResults);

fprintf('\nAll experiments completed.\n');
fprintf('Results folder: %s\n', output_folder);


%% ========================================================================
% NEDI
% ========================================================================
% NEDI 這裡只對 Y 亮度通道進行插值，Cb、Cr 色度通道則使用 Bicubic 放大。
% 若放大倍率為 4 倍，會連續執行兩次 2 倍的 NEDI。
function out = nedi_color(LR, s, W, reg, flatThr, doShift)
    ycc = rgb2ycbcr(LR);
    Y = ycc(:,:,1);
    for k = 1:log2(s)
        Y = nedi_2x(Y, W, reg, flatThr, doShift);
    end
    C = imresize(ycc(:,:,2:3), s, 'bicubic');
    out = ycbcr2rgb(cat(3, Y, C));
end

% 這個函式負責單次 2 倍 NEDI，分成兩個階段補上原本沒有像素值的位置。
function H = nedi_2x(X, W, reg, flatThr, doShift)
    [M, N] = size(X);
    p  = 14;                                   % 補邊，避免邊界處理
    Xp = padarray(X, [p p], 'symmetric');
    [Mp, Np] = size(Xp);
    Hp = zeros(2*Mp, 2*Np);
    Hp(1:2:end, 1:2:end) = Xp;                 % LR 像素放在奇數-奇數位置
    sz = size(Hp);
    half = W/2;

    % 第一階段先利用四個對角方向的鄰近像素，估計偶數列、偶數行的位置。
    % ---- 第一階段：四個對角鄰居補 (偶,偶) 位置 ----
    mo1 = [-1 -1; -1 1; 1 -1; 1 1];            % 補點時的鄰居（距離 sqrt(2)）
    to1 = 2 * mo1;                             % 訓練時的鄰居（距離加倍，幾何對偶）
    for i = (half+1):(Mp-half-1)
        for j = (half+1):(Np-half-1)
            r = 2*i;  c = 2*j;
            nb = Hp(sub2ind(sz, r+mo1(:,1), c+mo1(:,2)));
            if max(nb) - min(nb) < flatThr     % 平坦區域直接取平均
                Hp(r,c) = mean(nb);  continue;
            end
            [A, B] = ndgrid((r-(W-1)):2:(r+(W-1)), (c-(W-1)):2:(c+(W-1)));
            Hp(r,c) = nedi_predict(Hp, sz, A(:), B(:), to1, nb, reg);
        end
    end

    % 第二階段改用上下左右方向的鄰居，補上第一階段尚未處理的位置。
    % ---- 第二階段：旋轉 45 度，上下左右四個鄰居補剩下的位置 ----
    mo2 = [-1 0; 0 -1; 1 0; 0 1];              % 上、左、下、右
    to2 = [-1 -1; 1 -1; 1 1; -1 1];            % 對應旋轉後的 左上、左下、右下、右上
    lim = W - 1;
    [DR, DC] = ndgrid(-lim:lim, -lim:lim);
    keep = mod(DR+DC, 2) == 1 & abs(DR+DC) <= lim & abs(DR-DC) <= lim;
    dr = DR(keep);  dc = DC(keep);             % 旋轉後的菱形訓練視窗
    for r = (2*p-3):(2*(p+M)+3)
        for c = (2*p-3):(2*(p+N)+3)
            if mod(r+c, 2) == 0, continue; end % 偶數和的位置都已經是已知的
            nb = Hp(sub2ind(sz, r+mo2(:,1), c+mo2(:,2)));
            if max(nb) - min(nb) < flatThr
                Hp(r,c) = mean(nb);  continue;
            end
            Hp(r,c) = nedi_predict(Hp, sz, r+dr, c+dc, to2, nb, reg);
        end
    end

    % NEDI 的格點和 imresize（像素中心對齊）差半個像素，這裡補償
    if doShift
        Hp = imtranslate(Hp, [0.5 0.5], 'cubic');
    end
    H = Hp(2*p+1 : 2*(p+M), 2*p+1 : 2*(p+N));
    H = min(max(H,0),1);
end

% 根據訓練視窗中的像素關係求出權重，再用這組權重估計目前要補的像素值。
function v = nedi_predict(Hp, sz, A, B, to, nb, reg)
    % 用訓練視窗求權重 a = (C'C)^-1 C'y，再用權重補目前的像素
    y = Hp(sub2ind(sz, A, B));
    C = zeros(numel(A), 4);
    for q = 1:4
        C(:,q) = Hp(sub2ind(sz, A+to(q,1), B+to(q,2)));
    end
    G = C' * C;
    G = G + (reg*trace(G)/4 + 1e-9) * eye(4);  % 輕微正則化，避免矩陣奇異
    a = G \ (C' * y);
    v = a' * nb;
    lo = min(nb);  hi = max(nb);  rg = hi - lo;
    v = min(max(v, lo - 0.25*rg), hi + 0.25*rg);   % 限制過衝
end

%% ========================================================================
% Single-image IBP-style reconstruction
% ========================================================================
% 這裡實作的是單張影像的 IBP-style 方法，不是使用多張不同位置影像的傳統多影格版本。
function SR = single_image_ibp(LR, scale, numberOfIterations, stepSize)

    LR = im2double(LR);

    % 先用 Lanczos3 產生初始的高解析度影像，後續再透過迭代方式修正。
    % Initial high-resolution estimate.
    SR = imresize(LR, scale, 'lanczos3');

    for iteration = 1:numberOfIterations

        % Forward degradation model:
        % simulate the LR observation by downsampling the current estimate.
        simulatedLR = imresize(SR, 1 / scale, 'bicubic');

        % 比較原始 LR 和模擬降採樣結果，得到兩者之間的誤差。
        % Difference between observed LR and simulated LR.
        errorLR = LR - simulatedLR;

        % 將低解析度上的誤差放大回 HR 尺寸，作為這次迭代的修正量。
        % Back-project the LR error to the HR grid.
        correctionHR = imresize(errorLR, scale, 'bicubic');

        % Update the current HR estimate.
        SR = SR + stepSize * correctionHR;

        % Keep pixel values in the valid range.
        SR = min(max(SR, 0), 1);
    end
end

