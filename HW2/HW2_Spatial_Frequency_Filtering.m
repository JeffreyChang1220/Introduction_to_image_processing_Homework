
%% HW2 - Spatial and Frequency Filtering
% 使用 Astronaut 影像，比較 MATLAB imresize、Spatial Filter 和 Frequency Filter
% 先透過 Zero-interleaving 在原始像素之間補入零，再使用不同 Kernel 進行濾波
% 分別測試 2 倍與 4 倍放大，並比較三種實作方式的結果

clear;      
clc;         
close all;   


%% 1. 尋找資料夾位置


if isfolder(fullfile(pwd, 'LR'))

    dataRoot = pwd;

elseif isfolder(fullfile(pwd, 'HW2_Super_Resolution', 'LR'))

    dataRoot = fullfile(pwd, 'HW2_Super_Resolution');

elseif isfolder(fullfile(pwd, 'HW2_Super_Resolution', ...
        'HW2_Super_Resolution', 'LR'))

    dataRoot = fullfile(pwd, 'HW2_Super_Resolution', ...
        'HW2_Super_Resolution');

else
    error('Cannot find the LR folder.');
end


LR_folder = fullfile(dataRoot, 'LR');
HR2_folder = fullfile(dataRoot, 'HR( x2)');
HR4_folder = fullfile(dataRoot, 'HR( x4)');


if ~isfolder(HR2_folder) || ~isfolder(HR4_folder)
    error('Cannot find HR( x2) or HR( x4) folder.');
end


%% 2. 讀取原始影像


imageName = '01_Astronaut.png';


inputPath = fullfile(LR_folder, imageName);


if ~isfile(inputPath)
    error('Cannot find input image.');
end


I = imread(inputPath);


figure;
imshow(I);
title('Original Image');


%% 3. 設定插值方法與對應的 Kernel

% 三種要比較的插值方法
filterNames = {'Nearest', 'Bilinear', 'Bicubic'};

% Nearest Neighbor 使用的 Kernel
filterNearest = [1 1 0;
                 1 1 0;
                 0 0 0];

% Bilinear 使用的 Kernel
filterBilinear = [1 2 1;
                  2 4 2;
                  1 2 1] / 4;

% Bicubic 使用的 Kernel
filterBicubic = [1  4  6  4  1;
                 4 16 24 16  4;
                 6 24 36 24  6;
                 4 16 24 16  4;
                 1  4  6  4  1] / 64;

% 將三種 Kernel 放在同一個 cell array 中
% 後面可以依照方法編號選取對應的 Kernel
filterList = {filterNearest, filterBilinear, filterBicubic};


imresizeNames = {'nearest', 'bilinear', 'bicubic'};


%% 4. 設定輸出資料夾


outputFolder = fullfile(dataRoot, 'Spatial_Frequency_Results');


if ~isfolder(outputFolder)
    mkdir(outputFolder);
end

% 設定要測試的放大倍率
scaleList = [2 4];

% 建立空矩陣，之後用來儲存 PSNR 和 MS-SSIM 的計算結果
resultTable = [];


%% 5. 執行實驗

% 依序測試 2 倍與 4 倍放大
for scaleIndex = 1:length(scaleList)

    scale = scaleList(scaleIndex);

    % 計算需要進行幾次放大處理
    % 2 倍只需要執行一次，4 倍則需要連續執行兩次 2 倍放大
    stageNumber = log2(scale);

    % 根據目前的放大倍率，選擇對應的 HR 參考影像
    if scale == 2
        referencePath = fullfile(HR2_folder, imageName);
    else
        referencePath = fullfile(HR4_folder, imageName);
    end

    hasReference = isfile(referencePath);

    if hasReference
        referenceImage = imread(referencePath);
    end

    % 依序測試 Nearest、Bilinear 和 Bicubic
    for methodIndex = 1:length(filterNames)

        % 取得目前使用的插值方法名稱
        methodName = filterNames{methodIndex};

        % 取得該方法對應的 Kernel
        filterKernel = filterList{methodIndex};

        % 取得 imresize 使用的插值方法名稱
        resizeName = imresizeNames{methodIndex};


        %% 5.1 使用 MATLAB imresize 放大影像

        % 使用 imresize 直接將原始影像放大指定倍率
        resizeResult = imresize(I, scale, resizeName);


        %% 5.2 使用 Spatial Filter 放大影像

        spatialResult = I;

        % 依照放大倍率決定要執行幾次放大
        for stage = 1:stageNumber

            % 先進行 Zero-interleaving，再使用空間域濾波器處理
            spatialResult = zeroInterleaveFilter( ...
                spatialResult, filterKernel, 'spatial');

        end


        %% 5.3 使用 Frequency Filter 放大影像

        frequencyResult = I;

        for stage = 1:stageNumber

            % 先進行 Zero-interleaving，再使用頻率域濾波器處理
            frequencyResult = zeroInterleaveFilter( ...
                frequencyResult, filterKernel, 'frequency');

        end


        %% 5.4 將影像轉換成 uint8 格式

        % 濾波後的影像可能包含小數或超出 0~255 的數值
        % 所以先限制像素範圍，再轉換成 uint8
        resizeResult = convertToUint8(resizeResult);

        spatialResult = convertToUint8(spatialResult);

        frequencyResult = convertToUint8(frequencyResult);


        %% 5.5 顯示三種實作方式的比較結果

        figure('Name', sprintf('%s - %dx', methodName, scale), ...
            'Color', 'w');

        % 第一張：MATLAB imresize 的結果
        subplot(1, 3, 1);
        imshow(resizeResult);
        title('imresize');

        % 第二張：空間域濾波的結果
        subplot(1, 3, 2);
        imshow(spatialResult);
        title('Spatial Filter');

        % 第三張：頻率域濾波的結果
        subplot(1, 3, 3);
        imshow(frequencyResult);
        title('Frequency Filter');

        sgtitle(sprintf('%s - %dx', methodName, scale));


        %% 5.6 儲存比較圖

        figureName = sprintf('%s_%dx_Comparison.png', ...
            methodName, scale);

        saveas(gcf, fullfile(outputFolder, figureName));


        %% 5.7 分別儲存三種方法的影像

        % 儲存 imresize 的結果
        imwrite(resizeResult, fullfile(outputFolder, ...
            sprintf('%s_%dx_imresize.png', methodName, scale)));

        % 儲存 Spatial Filter 的結果
        imwrite(spatialResult, fullfile(outputFolder, ...
            sprintf('%s_%dx_Spatial.png', methodName, scale)));

        % 儲存 Frequency Filter 的結果
        imwrite(frequencyResult, fullfile(outputFolder, ...
            sprintf('%s_%dx_Frequency.png', methodName, scale)));


        %% 5.8 計算 PSNR 和 MS-SSIM

        if hasReference

            % 確認放大後的影像與參考影像尺寸是否相同
            if isequal(size(resizeResult), size(referenceImage))

                % 使用 RGB 彩色影像計算 PSNR
                resizePSNR = psnr(resizeResult, referenceImage);

                spatialPSNR = psnr(spatialResult, referenceImage);

                frequencyPSNR = psnr(frequencyResult, referenceImage);


                % MS-SSIM 使用灰階影像計算
                resizeGray = toGray(resizeResult);

                spatialGray = toGray(spatialResult);

                frequencyGray = toGray(frequencyResult);

                referenceGray = toGray(referenceImage);

                % 分別計算三種實作結果的 MS-SSIM
                resizeMSSSIM = multissim(resizeGray, referenceGray);

                spatialMSSSIM = multissim(spatialGray, referenceGray);

                frequencyMSSSIM = multissim(frequencyGray, referenceGray);


                %% 顯示目前的評估結果

                fprintf('\n========== %dx - %s ==========\n', ...
                    scale, methodName);

                fprintf('imresize   PSNR = %.4f dB, MS-SSIM = %.4f\n', ...
                    resizePSNR, resizeMSSSIM);

                fprintf('Spatial    PSNR = %.4f dB, MS-SSIM = %.4f\n', ...
                    spatialPSNR, spatialMSSSIM);

                fprintf('Frequency  PSNR = %.4f dB, MS-SSIM = %.4f\n', ...
                    frequencyPSNR, frequencyMSSSIM);

    
                resultTable = [resultTable;
                    scale, methodIndex, ...
                    resizePSNR, spatialPSNR, frequencyPSNR, ...
                    resizeMSSSIM, spatialMSSSIM, frequencyMSSSIM];

            else

                warning('%dx reference image size does not match.', scale);

            end

        else

            warning('HR reference image not found: %s', referencePath);

        end

    end

end


%% 6. 儲存影像品質評估結果

if ~isempty(resultTable)

    % 將數值矩陣轉換成表格，並設定各欄位名稱
    resultTable = array2table(resultTable, ...
        'VariableNames', {'Scale', 'Method', ...
        'imresize_PSNR', 'Spatial_PSNR', 'Frequency_PSNR', ...
        'imresize_MSSSIM', 'Spatial_MSSSIM', 'Frequency_MSSSIM'});

    % 將原本的數字編號轉換成對應的插值方法名稱
    resultTable.Method = categorical(resultTable.Method, ...
        [1 2 3], {'Nearest', 'Bilinear', 'Bicubic'});

    % 在命令視窗顯示完整評估結果
    disp(resultTable);

    % 將評估結果儲存成 CSV 檔案
    writetable(resultTable, fullfile(outputFolder, ...
        'Evaluation_Results.csv'));

end


%% Function 1：Zero-interleaving 與濾波處理

function outputImage = zeroInterleaveFilter(inputImage, kernel, filterType)

    % 取得輸入影像的高度、寬度及色彩通道數
    [rows, cols, channels] = size(inputImage);

    % 建立長寬各放大兩倍的空白影像
    % 初始值全部設為 0
    enlargedImage = zeros(2*rows, 2*cols, channels);

    %Zero-interleaving
    enlargedImage(1:2:2*rows, 1:2:2*cols, :) = ...
        double(inputImage);

    % 建立用來存放濾波結果的矩陣
    filteredImage = zeros(size(enlargedImage));

    % RGB 三個色彩通道分開進行濾波
    for channel = 1:channels

        % 取出目前要處理的色彩通道
        currentImage = enlargedImage(:, :, channel);

        if strcmpi(filterType, 'spatial')

            % Spatial Filter：
            % 直接在空間域使用 imfilter 進行濾波
            filteredImage(:, :, channel) = ...
                imfilter(currentImage, kernel);

        elseif strcmpi(filterType, 'frequency')

            % Frequency Filter：
            % 將影像與 Kernel 轉換到頻率域後進行運算
            filteredImage(:, :, channel) = ...
                frequencyFilter(currentImage, kernel);

        end

    end

    % 輸出完成濾波後的影像
    outputImage = filteredImage;

end


%% Function 2：頻率域濾波

function outputImage = frequencyFilter(inputImage, kernel)

    % 取得輸入影像的高度與寬度
    [rows, cols] = size(inputImage);

    % 取得 Kernel 的大小
    [kernelRows, kernelCols] = size(kernel);

    % 設定 FFT 的運算尺寸
    % 將尺寸擴大到影像與 Kernel 的完整卷積大小
    % 避免直接相乘時產生循環卷積的問題
    fftRows = rows + kernelRows - 1;

    fftCols = cols + kernelCols - 1;

    % MATLAB 的 imfilter 預設採用 correlation
    % 而頻率域相乘對應的是 convolution
    % 因此先將 Kernel 旋轉 180 度，讓兩者的運算結果一致
    kernel = rot90(kernel, 2);

    % 將影像與 Kernel 分別轉換到頻率域
    imageFFT = fft2(inputImage, fftRows, fftCols);

    kernelFFT = fft2(kernel, fftRows, fftCols);

    % 在頻率域將兩者相乘，再透過反傅立葉轉換回到空間域
    fullResult = real(ifft2(imageFFT .* kernelFFT));

    % 將完整卷積結果裁切成與原始輸入影像相同的大小
    % 使輸出尺寸與 imfilter 的結果一致
    startRow = floor(kernelRows / 2) + 1;

    startCol = floor(kernelCols / 2) + 1;

    outputImage = fullResult( ...
        startRow:startRow+rows-1, ...
        startCol:startCol+cols-1);

end


%% Function 3：將影像轉換成 uint8 格式

function outputImage = convertToUint8(inputImage)

    % 將像素值限制在 0 到 255 之間
    % 避免轉換格式時出現超出範圍的數值
    inputImage = min(max(inputImage, 0), 255);

    % 將像素值四捨五入後轉換成 uint8
    outputImage = uint8(round(inputImage));

end


%% Function 4：將 RGB 影像轉換成灰階影像

function grayImage = toGray(inputImage)

    % 如果輸入影像有三個色彩通道，就轉換成灰階
    if size(inputImage, 3) == 3

        grayImage = rgb2gray(inputImage);

    else

        % 如果本來就是灰階影像，就直接保留
        grayImage = inputImage;

    end

end
