%% Лабораторная работа № 9. Слияние изображений в MATLAB
% MATLAB R2026b Update 2. Совместимость с make_report.m 2.0.
% Редакция 2.0: регистрация, контроль общей области, устойчивые метрики.
% Источник задания: лабораторная работа № 9, разделы 4–5, с. 13–14.
clc;
clear;
close all;

%% 1. Параметры и исходные данные
file1 = 'Variant_07_Im_01';                  % Имя файла с расширением или без него
file2 = 'Variant_07_Im_02';
backend = 'auto';                % auto | wfusimg | local
maxSide = 1024;                  % Предельная длина стороны
wavelets = {'haar','db2','sym4','bior3.5'};
levels = [3 5];
rules = {'mean','mean'; 'max','min'};
ruleNames = {'mean-mean','max-min'};
outDir = fullfile('lab9_results_v2', ['run_' char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'))]);
minOverlap = 0.50;              % Минимальная доля прямоугольной области
minGain = 0.01;                 % Минимальный прирост SSIM и корреляции градиентов
rng(9,'twister');              % Воспроизводимость оценки соответствий

fprintf('Лабораторная работа № 9. Слияние изображений в MATLAB.\n');
fprintf('Цель: исследование вейвлет-слияния двух изображений одной сцены.\n');
fprintf('Версия MATLAB: %s\n', version);
fprintf('Методы: DWT, объединение коэффициентов, обратное DWT.\n');
fprintf('IHS и PCA относятся к альтернативным методам; пирамиды и DCT используют иные разложения.\n');

assert(ismember(backend,{'auto','wfusimg','local'}), 'Недопустимый режим расчёта.');
assert(exist('im2gray','file')~=0 && exist('imshowpair','file')~=0, ...
    'Требуется Image Processing Toolbox.');
% Входные файлы проверяются до лицензирования и контрольных расчётов DWT.
fprintf('\n1. Исходные данные и проверка форматов\n');
file1 = resolveImage(file1);
file2 = resolveImage(file2);
assert(~strcmp(file1,file2),'Указан один и тот же файл.');
fprintf('Регистрация PNG в imformats: %d.\n',~isempty(imformats('png')));
[A, orig1] = readGray(file1);
[B, orig2] = readGray(file2);
s1 = size(A); s2 = size(B);
[~,b1,e1]=fileparts(file1); [~,b2,e2]=fileparts(file2);
fprintf('Кадр 1: %s; %d x %d; %s.\n',[b1 e1],s1(2),s1(1),orig1);
fprintf('Кадр 2: %s; %d x %d; %s.\n',[b2 e2],s2(2),s2(1),orig2);

% Проверка реального доступа к Wavelet Toolbox, а не только наличия файла.
hasWavelet = false;
if ~strcmp(backend,'local') && exist('wfusimg','file')~=0
    try
        hasWavelet = logical(license('checkout','Wavelet_Toolbox'));
    catch
        hasWavelet = false;
    end
end
if strcmp(backend,'wfusimg') && ~hasWavelet
    error('lab9:WaveletUnavailable','Функция wfusimg или лицензия Wavelet Toolbox недоступна.');
end
if hasWavelet
    engine = 'wfusimg';
else
    engine = 'local';
end
fprintf('Механизм расчёта: %s.\n', engine);
if strcmp(engine,'local')
    fprintf('Резервная реализация DWT: периодическое продолжение, симметричное дополнение до кратности 2^lv.\n');
    fprintf('Функция wfusimg не выполнена; полного соответствия требованию задания нет.\n');
    fprintf('Численное совпадение с wfusimg при другом граничном режиме не предполагается.\n');
    for w = 1:numel(wavelets)
        % Контроль полного восстановления для каждого банка фильтров.
        T = reshape(sin(1:64*96),64,96);
        U = localFusion(T,T,wavelets{w},5,'mean','mean');
        e = max(abs(U(:)-T(:)));
        assert(e<1e-8,'Нарушена обратимость банка фильтров.');
        fprintf('Контроль обратимости %s: %.3e.\n',wavelets{w},e);
    end
else
    fprintf('Режим продолжения DWT: %s.\n',dwtmode('status','nodisp'));
end

if ~isfolder(outDir), mkdir(outDir); end
imwrite(im2uint16(A),fullfile(outDir,'img1_original_gray.png'));
imwrite(im2uint16(B),fullfile(outDir,'img2_original_gray.png'));

%% 2. Предварительная обработка
% Общий масштаб задаётся первым кадром; увеличение первого кадра исключено.
scale = min(1,maxSide/max(s1));
target = max(1,round(s1*scale));
assert(min(target)>=32,'Недостаточный размер для пяти уровней разложения.');
if abs(log((s1(2)/s1(1))/(s2(2)/s2(1))))>0.01
    fprintf('Ограничение: различие пропорций кадров; изменение размера искажает геометрию второго кадра.\n');
end
if ~isequal(s1,target), A = imresize(A,target,'bilinear','Antialiasing',true); end
if ~isequal(s2,target), B = imresize(B,target,'bilinear','Antialiasing',true); end
A = clip01(A); B = clip01(B);
assert(isequal(size(A),size(B)) && isa(A,'double') && isa(B,'double'));
img1 = A; img2 = B;
fprintf('Рабочий размер: %d x %d; тип: double; диапазон: [0, 1].\n',target(2),target(1));
fprintf('Основная серия выполняется без регистрации; дополнительная серия — после проверки совмещения.\n');
fprintf('Независимая нормализация контраста кадров не применялась.\n');
if strcmp(engine,'wfusimg')
    for w = 1:numel(wavelets)
        lm = wmaxlev(target,wavelets{w});
        if lm<max(levels)
            fprintf('Ограничение %s: рекомендуемая глубина %d; риск краевых эффектов при lv=5.\n',wavelets{w},lm);
        end
    end
end
imwrite(im2uint16(A),fullfile(outDir,'img1_used.png'));
imwrite(im2uint16(B),fullfile(outDir,'img2_used.png'));

%% 3. Основная серия (без регистрации)
pre = pairStats(A,B);
fprintf('\n2. Исходная пара\n');
printPair(pre);
newFig('Исходные кадры',[1100 440]);
imshowpair(A,B,'montage','Scaling','none'); title('Исходные кадры: 1 (слева), 2 (справа)');
newFig('Исходное наложение',[800 590]);
imshowpair(A,B,'falsecolor','Scaling','none'); title('Цветовое наложение до регистрации');
newFig('Исходные различия',[1100 440]);
t=tiledlayout(1,2,'TileSpacing','compact','Padding','compact');
nexttile; imshow(abs(A-B),[0 1]); colorbar; title('|I_1 - I_2|');
nexttile; histogram(A(:),0:1/64:1,'DisplayStyle','stairs','LineWidth',1.4); hold on;
histogram(B(:),0:1/64:1,'DisplayStyle','stairs','LineWidth',1.4); hold off;
legend('Кадр 1','Кадр 2','Location','best'); xlabel('Яркость'); ylabel('Число пикселей'); title('Распределение яркости');
title(t,'Различия исходных кадров');
[F,raw,metrics,meanCheck,MA,MB]=runSeries(A,B,wavelets,levels,rules,ruleNames,engine,fullfile(outDir,'original'));
fprintf('\n3. Основная серия: без регистрации (16 опытов)\n');
printSeries(metrics,meanCheck);
w0=find(strcmp(wavelets,'db2')); l0=find(levels==5);
xfusmean=F{w0,l0,1}; xfusmaxmin=F{w0,l0,2};
showMainSubplot(A,B,xfusmean,xfusmaxmin);
showFour('Локальные детали и выход за диапазон без регистрации', ...
    {double(MA),double(MB),abs(xfusmean-xfusmaxmin),double(raw{w0,l0,2}<-1e-10 | raw{w0,l0,2}>1+1e-10)}, ...
    {'Преимущественные градиенты 1','Преимущественные градиенты 2','Разность результатов','max-min: выход за диапазон'});
patchSize=min([128,size(A)]);
q=conv2(ones(patchSize,1)/patchSize,ones(1,patchSize)/patchSize,abs(A-B),'valid');
[~,p]=max(q(:)); [y,x]=ind2sub(size(q),p); rp=y:y+patchSize-1; cp=x:x+patchSize-1;
showFour(sprintf('Фрагмент без регистрации: x=%d, y=%d',x,y), ...
    {A(rp,cp),B(rp,cp),xfusmean(rp,cp),xfusmaxmin(rp,cp)}, ...
    {'Кадр 1','Кадр 2','mean-mean','max-min'});
newFig('Результаты montage',[1100 440]);
imshowpair(xfusmean,xfusmaxmin,'montage','Scaling','none'); title('db2, L=5: mean-mean (слева), max-min (справа)');
newFig('Наложение результатов',[800 590]);
imshowpair(xfusmean,xfusmaxmin,'falsecolor','Scaling','none'); title('Цветовое наложение результатов слияния');
showFamily(F,wavelets,levels,ruleNames,'Без регистрации');
printDepth(F,wavelets,levels,ruleNames);
showMetrics(metrics,'Основная серия');

%% 4. Дополнительная регистрация: кадр 2 -> кадр 1
fprintf('\n4. Дополнительное исследование геометрической регистрации\n');
fprintf('Порог площади общей области: %.0f%%; порог прироста SSIM и корреляции: %.3f.\n',100*minOverlap,minGain);
try
    registrationSelfTest();
    [reg,registrationTable]=registerPair(A,B,minOverlap,minGain);
catch ME
    fprintf('Дополнительная регистрация прервана: %s (%s).\n',ME.message,ME.identifier);
    [registrationTable,~,rects]=evaluateAll(A,B,{'identity'},{eye(3)},0,NaN,minOverlap,minGain,true);
    reg=struct('accepted',false,'name','identity','H',eye(3),'warped',B,'valid',true(size(B)), ...
        'rect',rects{1},'score',0,'candidate',1);
end
writetable(registrationTable,fullfile(outDir,'registration_candidates.csv'));
printRegistration(registrationTable);
Breg=reg.warped; valid=reg.valid; rect=reg.rect;
% Регистрация принимается только при прохождении критериев; при отказе
% дополнительная серия не выдаётся за улучшенный результат.
Freg={}; rawReg={}; metricsReg=table; meanCheckReg=[];
Fcrop={}; rawCrop={}; metricsCrop=table; meanCheckCrop=[];
extraMetrics=table; Aroi=[]; Broi=[]; BregRoi=[];
roiBefore=struct; roiAfter=struct; MAreg=[]; MBreg=[];
if reg.accepted
    rr=rect(1):rect(2); cc=rect(3):rect(4);
    Aroi=A(rr,cc); Broi=B(rr,cc); BregRoi=Breg(rr,cc);
    assert(all(valid(rr,cc),'all'),'Обнаружены недействительные пикселы в общей области.');
    roiBefore=pairStats(Aroi,Broi); roiAfter=pairStats(Aroi,BregRoi);
    fprintf('Принята модель: %s.\n',reg.name);
    fprintf('Общая область: x=%d:%d, y=%d:%d; %d x %d; %.2f%% кадра 1.\n', ...
        cc(1),cc(end),rr(1),rr(end),numel(cc),numel(rr),100*numel(Aroi)/numel(A));
    fprintf('Матрица преобразования кадра 2 в кадр 1 (столбцовые координаты):\n');
    for k=1:3, fprintf('  % .8f % .8f % .8f\n',reg.H(k,:)); end
    fprintf('До регистрации, в общей области:\n'); printPair(roiBefore);
    fprintf('После регистрации, в той же области:\n'); printPair(roiAfter);
    fprintf('Изменение SSIM пары: %+.6f; корреляции градиентов: %+.6f; MAE: %+.6f.\n', ...
        roiAfter.ssim-roiBefore.ssim,roiAfter.gc-roiBefore.gc,roiAfter.mae-roiBefore.mae);
    fprintf('Интерполяция: билинейная; пикселы вне области перекрытия исключены.\n');
    imwrite(im2uint16(Breg),fullfile(outDir,'registered_full.png'));
    imwrite(valid,fullfile(outDir,'valid_overlap_mask.png'));
    imwrite(im2uint16(Aroi),fullfile(outDir,'roi_fixed.png'));
    imwrite(im2uint16(Broi),fullfile(outDir,'roi_before.png'));
    imwrite(im2uint16(BregRoi),fullfile(outDir,'roi_after.png'));
    newFig('Общая область регистрации',[1100 440]);
    t=tiledlayout(1,2,'TileSpacing','compact','Padding','compact');
    nexttile; imshow(valid); hold on; rectangle('Position',[cc(1)-.5 rr(1)-.5 numel(cc) numel(rr)],'EdgeColor','r','LineWidth',1.5); hold off; title('Маска и область слияния');
    nexttile; imshow(Breg,[0 1]); hold on; rectangle('Position',[cc(1)-.5 rr(1)-.5 numel(cc) numel(rr)],'EdgeColor','r','LineWidth',1.5); hold off; title('Зарегистрированный кадр 2');
    title(t,'Область допустимых отсчётов');
    newFig('Наложение до и после',[1100 440]);
    t=tiledlayout(1,2,'TileSpacing','compact','Padding','compact');
    nexttile; imshowpair(Aroi,Broi,'falsecolor','Scaling','none'); title(sprintf('До: SSIM=%.4f',roiBefore.ssim));
    nexttile; imshowpair(Aroi,BregRoi,'falsecolor','Scaling','none'); title(sprintf('После: SSIM=%.4f',roiAfter.ssim));
    title(t,'Пространственное соответствие в одной области');
    newFig('Разности до и после',[1100 440]);
    t=tiledlayout(1,2,'TileSpacing','compact','Padding','compact');
    nexttile; imshow(abs(Aroi-Broi),[0 1]); colorbar; title(sprintf('До: MAE=%.4f',roiBefore.mae));
    nexttile; imshow(abs(Aroi-BregRoi),[0 1]); colorbar; title(sprintf('После: MAE=%.4f',roiAfter.mae));
    title(t,'Абсолютная разность кадров');

    %% 5. Контролируемое сравнение: одинаковая область и параметры
    [Fcrop,rawCrop,metricsCrop,meanCheckCrop]=runSeries(Aroi,Broi,wavelets,levels,rules,ruleNames,engine,fullfile(outDir,'roi_before'));
    [Freg,rawReg,metricsReg,meanCheckReg,MAreg,MBreg]=runSeries(Aroi,BregRoi,wavelets,levels,rules,ruleNames,engine,fullfile(outDir,'roi_after'));
    fprintf('\n5. Слияние в общей области: 16 опытов до и 16 после регистрации\n');
    fprintf('Метрики каждой серии вычислены относительно её входных кадров.\n');
    fprintf('SSIM1 использует неизменный кадр 1; SSIM2 — разные версии кадра 2.\n');
    fprintf('Маски преимущественных градиентов определены отдельно для каждой пары.\n');
    printSeries(metricsReg,meanCheckReg);
    printDepth(Freg,wavelets,levels,ruleNames);
    if strcmp(engine,'wfusimg')
        for w=1:numel(wavelets)
            lm=wmaxlev(size(Aroi),wavelets{w});
            if lm<max(levels), fprintf('ROI, %s: рекомендуемая глубина %d; возможны краевые эффекты при L=5.\n',wavelets{w},lm); end
        end
    end
    fprintf('Контроль mean-mean до регистрации в ROI: %.3e.\n',max(meanCheckCrop(:)));
    compareTable=table(metricsReg.Wavelet,metricsReg.Level,metricsReg.Rule, ...
        metricsCrop.Gradient,metricsReg.Gradient,metricsReg.Gradient-metricsCrop.Gradient, ...
        metricsCrop.SSIM1,metricsReg.SSIM1,metricsReg.SSIM1-metricsCrop.SSIM1, ...
        metricsCrop.SSIM2,metricsReg.SSIM2,metricsCrop.ClipPct,metricsReg.ClipPct, ...
        'VariableNames',{'Wavelet','Level','Rule','G_before','G_after','DeltaG','SSIM1_before','SSIM1_after','DeltaSSIM1','SSIM2_before','SSIM2_after','Clip_before','Clip_after'});
    writetable(compareTable,fullfile(outDir,'registration_fusion_comparison.csv'));
    fprintf('\n%-8s %2s %-9s %9s %9s %9s %9s\n','Wavelet','L','Rule','G_before','G_after','SSIM1_b','SSIM1_a');
    for k=1:height(compareTable)
        fprintf('%-8s %2d %-9s %9.5f %9.5f %9.4f %9.4f\n',compareTable.Wavelet{k},compareTable.Level(k),compareTable.Rule{k}, ...
            compareTable.G_before(k),compareTable.G_after(k),compareTable.SSIM1_before(k),compareTable.SSIM1_after(k));
    end
    showFour('Слияние после регистрации',{Aroi,BregRoi,Freg{w0,l0,1},Freg{w0,l0,2}}, ...
        {'Кадр 1','Кадр 2 после регистрации','db2, L=5: mean-mean','db2, L=5: max-min'});
    showFour('Влияние регистрации: одинаковая область',{Fcrop{w0,l0,1},Freg{w0,l0,1},Fcrop{w0,l0,2},Freg{w0,l0,2}}, ...
        {'mean-mean: до','mean-mean: после','max-min: до','max-min: после'});
    showFamily(Freg,wavelets,levels,ruleNames,'После регистрации');
    showMetrics(metricsReg,'Серия после регистрации');
    showFour('Локальные детали и выход за диапазон после регистрации', ...
        {double(MAreg),double(MBreg),abs(Freg{w0,l0,1}-Freg{w0,l0,2}),double(rawReg{w0,l0,2}<-1e-10 | rawReg{w0,l0,2}>1+1e-10)}, ...
        {'Преимущественные градиенты 1','Преимущественные градиенты 2','Разность результатов','max-min: выход за диапазон'});
    % Локальный анализ в одной системе координат; положение ROI выбрано по
    % наибольшему среднему абсолютному различию до регистрации.
    patchSize=min([128,size(Aroi)]);
    q=conv2(ones(patchSize,1)/patchSize,ones(1,patchSize)/patchSize,abs(Aroi-Broi),'valid');
    [~,p]=max(q(:)); [y,x]=ind2sub(size(q),p); rp=y:y+patchSize-1; cp=x:x+patchSize-1;
    showFour(sprintf('Локальное сравнение: x=%d, y=%d',cc(x),rr(y)), ...
        {Fcrop{w0,l0,1}(rp,cp),Freg{w0,l0,1}(rp,cp),Fcrop{w0,l0,2}(rp,cp),Freg{w0,l0,2}(rp,cp)}, ...
        {'mean-mean: до','mean-mean: после','max-min: до','max-min: после'});
    % Дополнительное правило, ориентированное на сохранение деталей.
    [Fextra,rawExtra,extraMetrics,~]=runSeries(Aroi,BregRoi,{'db2'},levels,{'mean','max'},{'mean-max'},engine,fullfile(outDir,'roi_mean_max'));
    fprintf('\n6. Дополнительное правило mean-max (db2, L=3 и L=5)\n');
    fprintf('Коэффициенты аппроксимации усреднены; детали выбраны по максимальному модулю.\n');
    printSeries(extraMetrics,[]);
    for k=1:height(extraMetrics)
        j=find(strcmp(metricsReg.Wavelet,'db2') & metricsReg.Level==extraMetrics.Level(k) & strcmp(metricsReg.Rule,'max-min'),1);
        fprintf('L=%d, mean-max относительно max-min: G=%+.6f; E1=%+.5f; E2=%+.5f; Out=%+.3f п.п.\n', ...
            extraMetrics.Level(k),extraMetrics.Gradient(k)-metricsReg.Gradient(j), ...
            extraMetrics.DetailError1(k)-metricsReg.DetailError1(j),extraMetrics.DetailError2(k)-metricsReg.DetailError2(j), ...
            extraMetrics.ClipPct(k)-metricsReg.ClipPct(j));
    end
    showRules(Freg,Fextra,w0,levels);
else
    fprintf('Регистрация отклонена: ни одна модель не прошла установленные критерии.\n');
    fprintf('Дополнительное слияние не выполнено; сохранена основная серия.\n');
    Fextra={}; rawExtra={}; compareTable=table;
end

%% 6. Заключение и сохранение
fprintf('\n7. Заключение\n');
printConclusion(metrics,meanCheck,'Основная серия');
if reg.accepted
    fprintf('В общей области SSIM исходной пары изменился с %.4f до %.4f.\n',roiBefore.ssim,roiAfter.ssim);
    fprintf('Корреляция градиентов изменилась с %.4f до %.4f.\n',roiBefore.gc,roiAfter.gc);
    printConclusion(metricsReg,meanCheckReg,'Серия после регистрации');
    for r=1:numel(ruleNames)
        k=find(strcmp(metricsReg.Wavelet,'db2') & metricsReg.Level==5 & strcmp(metricsReg.Rule,ruleNames{r}),1);
        fprintf('db2, L=5, %s: изменение G=%+.6f; SSIM1=%+.6f.\n',ruleNames{r},compareTable.DeltaG(k),compareTable.DeltaSSIM1(k));
    end
    fprintf('Улучшение метрик соответствия подтверждено на использованных данных, а не на независимом эталоне.\n');
    fprintf('Единое глобальное преобразование не устраняет произвольный параллакс и перемещение объектов.\n');
    fprintf('Интерполяция и изменение масок влияют на градиентные оценки.\n');
else
    fprintf('Подтверждённое улучшение пространственного соответствия не установлено.\n');
end
fprintf('SSIM и градиентные показатели не являются доказательством полноты сохранения информации.\n');
fprintf('Эталон отсутствует; единый объективно лучший результат не установлен.\n');
if strcmp(engine,'local')
    fprintf('Ограничение: обязательная функция wfusimg недоступна; выполнен резервный DWT.\n');
end
writetable(metrics,fullfile(outDir,'fusion_metrics.csv'));
save(fullfile(outDir,'fusion_data.mat'),'img1','img2','F','raw','metrics','meanCheck','MA','MB', ...
    'wavelets','levels','rules','ruleNames','engine','file1','file2','xfusmean','xfusmaxmin', ...
    'reg','registrationTable','Aroi','Broi','BregRoi','roiBefore','roiAfter','Fcrop','rawCrop','metricsCrop','meanCheckCrop', ...
    'Freg','rawReg','metricsReg','meanCheckReg','MAreg','MBreg','Fextra','rawExtra','extraMetrics','compareTable');
figs=findall(groot,'Type','figure');
[~,ord]=sort([figs.Number]); figs=figs(ord);
for k=1:numel(figs)
    figPath=fullfile(outDir,sprintf('figure_%02d.png',k));
    try
        exportgraphics(figs(k),figPath,'Resolution',150,'BackgroundColor','white');
    catch
        print(figs(k),figPath,'-dpng','-r150');
    end
end
fprintf('Число опытов слияния: %d; графических результатов: %d.\n',height(metrics)+height(metricsCrop)+height(metricsReg)+height(extraMetrics),numel(figs));
fprintf('Каталог результатов: %s.\n',outDir);
drawnow;

%% Расчёт серий и количественная оценка
function [F,raw,T,meanCheck,MA,MB]=runSeries(A,B,waves,levels,rules,names,engine,folder)
    if ~isfolder(folder), mkdir(folder); end
    n=numel(waves)*numel(levels)*size(rules,1);
    F=cell(numel(waves),numel(levels),size(rules,1)); raw=F;
    Wavelet=cell(n,1); Rule=cell(n,1); Level=zeros(n,1);
    Mean=zeros(n,1); SD=Mean; Entropy=Mean; Gradient=Mean; SSIM1=Mean; SSIM2=Mean; ClipPct=Mean; Seconds=Mean;
    DetailError1=nan(n,1); DetailError2=nan(n,1); meanCheck=nan(numel(waves),numel(levels));
    GA=gradmag(A); GB=gradmag(B); MA=GA>1.25*GB & GA>0.01; MB=GB>1.25*GA & GB>0.01;
    ref=(A+B)/2; k=0;
    for w=1:numel(waves)
        for l=1:numel(levels)
            for r=1:size(rules,1)
                k=k+1; wv=waves{w}; lv=levels(l); ticID=tic;
                if strcmp(engine,'wfusimg')
                    R=wfusimg(A,B,wv,lv,rules{r,1},rules{r,2});
                else
                    R=localFusion(A,B,wv,lv,rules{r,1},rules{r,2});
                end
                Seconds(k)=toc(ticID);
                assert(isequal(size(R),size(A)) && isreal(R) && all(isfinite(R(:))),'Некорректный результат слияния.');
                raw{w,l,r}=R; C=clip01(R);
                % Расчёт выполнен для всех банков. Для подтверждённого
                % линейного правила единый аналитический эквивалент исключает
                % ложное ранжирование и скачки округления в гистограмме.
                if strcmp(names{r},'mean-mean')
                    e=max(abs(R-ref),[],'all'); meanCheck(w,l)=e;
                    if e<=1e-8, C=ref; end
                end
                F{w,l,r}=C; Wavelet{k}=wv; Level(k)=lv; Rule{k}=names{r};
                Mean(k)=mean(C(:)); SD(k)=std(C(:),1); Entropy(k)=entropy(im2uint8(C));
                GC=gradmag(C); Gradient(k)=mean(GC(:));
                SSIM1(k)=ssim(C,A,'DynamicRange',1); SSIM2(k)=ssim(C,B,'DynamicRange',1);
                ClipPct(k)=100*mean(R(:)<-1e-10 | R(:)>1+1e-10);
                if any(MA(:)), DetailError1(k)=mean(abs(GC(MA)-GA(MA))); end
                if any(MB(:)), DetailError2(k)=mean(abs(GC(MB)-GB(MB))); end
                imwrite(im2uint16(C),fullfile(folder,sprintf('%s_L%d_%s.png',strrep(wv,'.','p'),lv,names{r})));
            end
        end
    end
    T=table(Wavelet,Level,Rule,Mean,SD,Entropy,Gradient,SSIM1,SSIM2,ClipPct,DetailError1,DetailError2,Seconds);
    writetable(T,fullfile(folder,'metrics.csv'));
end

function S=pairStats(A,B)
    S.mae=mean(abs(A-B),'all'); S.ssim=ssim(A,B,'DynamicRange',1);
    S.gc=gradientCorr(A,B); S.rmse=sqrt(mean((A-B).^2,'all'));
    S.mean=[mean(A(:)),mean(B(:))]; S.sd=[std(A(:),1),std(B(:),1)];
    S.gradient=[mean(gradmag(A),'all'),mean(gradmag(B),'all')];
end

function c=gradientCorr(A,B)
    % Корреляция двух компонент градиента на одинаковой сетке.
    [ax,ay]=gradient(imgaussfilt(A,1)); [bx,by]=gradient(imgaussfilt(B,1));
    a=[ax(:);ay(:)]; b=[bx(:);by(:)]; a=a-mean(a); b=b-mean(b);
    d=norm(a)*norm(b); if d<=eps, c=0; else, c=max(-1,min(1,dot(a,b)/d)); end
end

function printPair(S)
    fprintf('MAE=%.6f; RMSE=%.6f; SSIM=%.6f; корреляция градиентов=%.6f.\n',S.mae,S.rmse,S.ssim,S.gc);
    for k=1:2
        fprintf('Кадр %d: яркость %.4f; СКО %.4f; средний градиент %.6f.\n',k,S.mean(k),S.sd(k),S.gradient(k));
    end
end

function printSeries(T,C)
    fprintf('H: энтропия, бит (256 уровней); G: средний модуль градиента.\n');
    fprintf('E1/E2: ошибка в масках преимущественных градиентов; NaN: пустая маска.\n');
    fprintf('Out: выход за [0,1] до ограничения, %% (допуск 1e-10).\n');
    if ~isempty(C)
        fprintf('Максимальное отклонение mean-mean от (I1+I2)/2: %.3e.\n',max(C(:)));
        fprintf('При отклонении <=1e-8 для метрик и PNG используется точное усреднение.\n');
        fprintf('Фактические результаты DWT до ограничения сохранены в MAT.\n');
    end
    fprintf('%-8s %2s %-9s %6s %7s %6s %6s %6s %7s %7s\n','Wavelet','L','Rule','H','G','SSIM1','SSIM2','Out','E1','E2');
    for k=1:height(T)
        fprintf('%-8s %2d %-9s %6.3f %7.4f %6.3f %6.3f %6.2f %7.4f %7.4f\n', ...
            T.Wavelet{k},T.Level(k),T.Rule{k},T.Entropy(k),T.Gradient(k),T.SSIM1(k),T.SSIM2(k),T.ClipPct(k),T.DetailError1(k),T.DetailError2(k));
    end
end

function printDepth(F,waves,levels,names)
    fprintf('RMSE результатов при L=%d и L=%d:\n',levels(1),levels(2));
    for w=1:numel(waves)
        fprintf('  %-8s',waves{w});
        for r=1:numel(names)
            fprintf(' %s=%.6f',names{r},sqrt(mean((F{w,1,r}-F{w,2,r}).^2,'all')));
        end
        fprintf('\n');
    end
end

function printConclusion(T,C,seriesName)
    fprintf('%s.\n',seriesName);
    if ~isempty(C) && max(C(:))<=1e-8
        fprintf('Восемь результатов mean-mean эквивалентны попиксельному среднему; ранжирование вейвлетов не обосновано.\n');
    elseif ~isempty(C)
        fprintf('Контроль линейности mean-mean не пройден при допуске 1e-8.\n');
    end
    i=find(strcmp(T.Wavelet,'db2') & T.Level==5 & strcmp(T.Rule,'mean-mean'),1);
    j=find(strcmp(T.Wavelet,'db2') & T.Level==5 & strcmp(T.Rule,'max-min'),1);
    if ~isempty(i) && ~isempty(j)
        fprintf('db2, L=5: max-min относительно mean-mean: G %+.6f; H %+.4f; E1 %+.5f; E2 %+.5f.\n', ...
            T.Gradient(j)-T.Gradient(i),T.Entropy(j)-T.Entropy(i),T.DetailError1(j)-T.DetailError1(i),T.DetailError2(j)-T.DetailError2(i));
        fprintf('Изменение SSIM1 %+.4f; SSIM2 %+.4f; выхода за диапазон %+.3f п.п.\n', ...
            T.SSIM1(j)-T.SSIM1(i),T.SSIM2(j)-T.SSIM2(i),T.ClipPct(j)-T.ClipPct(i));
    end
    if ~isempty(i) && ~isempty(j)
        if T.Gradient(j)<T.Gradient(i)-1e-6
            fprintf('При max-min зарегистрировано снижение выраженности локальных перепадов.\n');
        elseif T.Gradient(j)>T.Gradient(i)+1e-6
            fprintf('При max-min зарегистрировано увеличение среднего градиента.\n');
        else
            fprintf('Средний градиент практически не изменился.\n');
        end
        if all([T.DetailError1(j)-T.DetailError1(i),T.DetailError2(j)-T.DetailError2(i)]>1e-6)
            fprintf('Преимущество max-min по ошибкам преимущественных градиентов не подтверждено.\n');
        end
    end
    fprintf('Правило min выбирает детали меньшего модуля; сохранение контрастных деталей не гарантировано.\n');
end

function showMainSubplot(A,B,C,D)
    sz=size(A); h=max(500,min(980,round(1100*sz(1)/sz(2)+100)));
    newFig('Основные результаты без регистрации',[1100 h]);
    P={A,B,C,D}; labels={'Кадр 1','Кадр 2','db2, L=5: mean-mean','db2, L=5: max-min'};
    positions=[.02 .52 .46 .40; .52 .52 .46 .40; .02 .045 .46 .40; .52 .045 .46 .40];
    for k=1:4
        subplot('Position',positions(k,:)); imshow(P{k},[0 1]); title(labels{k},'Interpreter','none');
    end
    sgtitle('Основные результаты слияния без регистрации');
end

function showFour(name,images,labels)
    sz=size(images{1}); h=max(500,min(980,round(1100*sz(1)/sz(2)+100)));
    newFig(name,[1100 h]); t=tiledlayout(2,2,'TileSpacing','compact','Padding','compact');
    for k=1:4, nexttile; imshow(images{k},[0 1]); title(labels{k},'Interpreter','none'); end
    title(t,name,'Interpreter','none');
end

function showFamily(F,waves,levels,names,prefix)
    sz=size(F{1}); h=max(410,min(800,round(1450*sz(1)/sz(2)/2+100)));
    for r=1:numel(names)
        name=[prefix ': ' names{r}]; newFig(name,[1450 h]);
        t=tiledlayout(numel(levels),numel(waves),'TileSpacing','compact','Padding','compact');
        for l=1:numel(levels)
            for w=1:numel(waves), nexttile; imshow(F{w,l,r},[0 1]); title(sprintf('%s, L=%d',waves{w},levels(l))); end
        end
        title(t,name);
    end
end

function showRules(F,Fextra,w,levels)
    sz=size(F{w,1,1}); h=max(480,min(950,round(1380*sz(1)/sz(2)*2/3+100)));
    newFig('Дополнительное сравнение правил',[1380 h]);
    t=tiledlayout(2,3,'TileSpacing','compact','Padding','compact');
    names={'mean-mean','max-min','mean-max'};
    for l=1:numel(levels)
        images={F{w,l,1},F{w,l,2},Fextra{1,l,1}};
        for r=1:3
            nexttile; imshow(images{r},[0 1]); title(sprintf('%s, L=%d',names{r},levels(l)));
        end
    end
    title(t,'db2: сравнение правил в общей области после регистрации');
end

function showMetrics(T,name)
    newFig(['Метрики: ' name],[1200 680]); t=tiledlayout(2,2,'TileSpacing','compact','Padding','compact');
    x=1:height(T); labels=compose('%d',x);
    nexttile; bar(x,T.Gradient); title('Средний градиент'); ylabel('G'); grid on; xticks(x); xticklabels(labels);
    nexttile; bar(x,[T.SSIM1 T.SSIM2]); title('Структурное сходство'); ylabel('SSIM'); legend('Кадр 1','Кадр 2','Location','best'); grid on; xticks(x);
    nexttile; bar(x,T.ClipPct); title('Выход за диапазон'); ylabel('%'); grid on; xticks(x); xlabel('Опыт');
    nexttile; bar(x,[T.DetailError1 T.DetailError2]); title('Ошибки преимущественных градиентов'); ylabel('E'); legend('E1','E2','Location','best'); grid on; xticks(x); xlabel('Опыт');
    title(t,[name ': численные показатели']);
end

%% Регистрация и проверка допустимости преобразований
function registrationSelfTest()
    V=false(8,10); V(2:7,3:9)=true; V(1,3)=true;
    assert(isequal(maxRectangle(V),[2 7 3 9]),'lab9:SelfTest','Ошибка выделения общей области.');
    [x,y]=meshgrid(20:30:110,20:30:110); X=[x(:),y(:)];
    H=[1.02 .04 12; -.03 .98 -5; .0002 -.00015 1]; Y=mapPoints(H,X);
    M=fitModel(X,Y,'projective'); assert(~isempty(M) && max(abs(mapPoints(M,X)-Y),[],'all')<1e-8, ...
        'lab9:SelfTest','Ошибка проективной модели.');
    Y(1:3,:)=Y(1:3,:)+60; [M,n,e]=robustFit(X,Y,'projective',.1);
    assert(~isempty(M) && n==size(X,1)-3 && e<1e-8,'lab9:SelfTest','Ошибка робастной оценки.');
    I=zeros(64); I(20:35,20:35)=1; [W,V]=warpChecked(I,[1 0 7;0 1 -3;0 0 1]);
    assert(W(17,27)>.99 && W(20,20)<.01 && V(17,27),'lab9:SelfTest','Ошибка направления преобразования.');
    fprintf('Контроль регистрации: выделение ROI, проективная модель, выбросы, направление переноса — пройден.\n');
end

function [reg,T]=registerPair(A,B,minOverlap,minGain)
    names={'identity'}; matrices={eye(3)}; counts=0; residuals=NaN;
    % Нормализованная градиентная корреляция (R2026b) и фазовая корреляция.
    for type={'translation','rigid','similarity'}
        for method={'gradcorr','phasecorr'}
            tag=[type{1} '-' method{1}];
            try
                if strcmp(method{1},'gradcorr')
                    tf=imregcorr(B,A,type{1}); % по умолчанию gradcorr в R2026b
                else
                    tf=imregcorr(B,A,type{1},'Method','phasecorr');
                end
                names{end+1}=tag; matrices{end+1}=tf.A; counts(end+1)=0; residuals(end+1)=NaN;
            catch ME
                fprintf('Модель %s: расчёт недоступен (%s).\n',tag,ME.identifier);
            end
        end
    end
    % Необязательный Computer Vision Toolbox; отказ не прерывает работу.
    if exist('detectSIFTFeatures','file') && exist('extractFeatures','file') && exist('matchFeatures','file')
        try
            pa=detectSIFTFeatures(im2single(A)); pb=detectSIFTFeatures(im2single(B));
            [fa,va]=extractFeatures(im2single(A),pa.selectStrongest(1500));
            [fb,vb]=extractFeatures(im2single(B),pb.selectStrongest(1500));
            pairs=matchFeatures(fb,fa,'Unique',true,'MaxRatio',0.75);
            if size(pairs,1)>=8
                X=vb.Location(pairs(:,1),:); Y=va.Location(pairs(:,2),:);
                for type={'affine','projective'}
                    [H,n,e]=robustFit(X,Y,type{1},3);
                    if ~isempty(H)
                        names{end+1}=['SIFT-' type{1}]; matrices{end+1}=H; counts(end+1)=n; residuals(end+1)=e;
                    end
                end
            end
        catch ME
            fprintf('SIFT: расчёт недоступен (%s).\n',ME.identifier);
        end
    end
    % Поиск лучшего начального приближения по метрикам общей области.
    [~,bestSeed]=evaluateAll(A,B,names,matrices,counts,residuals,minOverlap,minGain,false);
    % Аффинная оптимизация по интенсивности с начальным приближением.
    % Проективную матрицу не преобразуем в аффинную.
    seed=matrices{bestSeed};
    if norm(seed(3,1:2))>1e-10, seed=eye(3); end
    try
        [opt,metric]=imregconfig('multimodal'); opt.MaximumIterations=150;
        tf=imregtform(B,A,'affine',opt,metric,'InitialTransformation',affinetform2d(seed/seed(3,3)),'PyramidLevels',3);
        names{end+1}='affine-MI'; matrices{end+1}=tf.A; counts(end+1)=0; residuals(end+1)=NaN;
    catch ME
        fprintf('Аффинная оптимизация: расчёт недоступен (%s).\n',ME.identifier);
    end
    % Резервный поиск соответствий без Computer Vision Toolbox:
    % углы Харриса, локальная нормированная корреляция, робастная оценка.
    [~,bestSeed]=evaluateAll(A,B,names,matrices,counts,residuals,minOverlap,minGain,false);
    seeds=unique([1 bestSeed],'stable');
    for si=seeds
        try
            [W,V]=warpChecked(B,matrices{si});
            [X,Y]=patchMatches(A,W,V,matrices{si});
            fprintf('Локальные соответствия (%s): %d.\n',names{si},size(X,1));
            if size(X,1)<8, continue; end
            for type={'affine','projective'}
                [H,n,e]=robustFit(X,Y,type{1},3.5);
                if ~isempty(H)
                    names{end+1}=sprintf('patch-%s-%d',type{1},si); matrices{end+1}=H; counts(end+1)=n; residuals(end+1)=e;
                end
            end
        catch ME
            fprintf('Локальные соответствия: расчёт недоступен (%s).\n',ME.identifier);
        end
    end
    [T,k,rects]=evaluateAll(A,B,names,matrices,counts,residuals,minOverlap,minGain,true);
    reg.accepted=k~=1 && T.Accepted(k); reg.name=names{k}; reg.H=matrices{k};
    [reg.warped,reg.valid]=warpChecked(B,reg.H); reg.rect=rects{k};
    reg.score=T.Score(k); reg.candidate=k;
end

function [T,best,rects]=evaluateAll(A,B,names,Hs,counts,residuals,minOverlap,minGain,finalPass)
    n=numel(names); Model=names(:); Overlap=zeros(n,1); SSIMbefore=nan(n,1); SSIMafter=SSIMbefore;
    GCbefore=SSIMbefore; GCafter=SSIMbefore; MAEbefore=SSIMbefore; MAEafter=SSIMbefore; Score=-inf(n,1);
    Inliers=counts(:); ReprojRMSE=residuals(:); Accepted=false(n,1); rects=cell(n,1); Status=repmat({'Недопустимая геометрия'},n,1);
    for k=1:n
        try
            [W,V]=warpChecked(B,Hs{k});
            if k==1, rect=[1 size(A,1) 1 size(A,2)]; else, rect=maxRectangle(V); end
            rects{k}=rect;
            if isempty(rect), Status{k}='Нет общей области'; continue; end
            rr=rect(1):rect(2); cc=rect(3):rect(4);
            Overlap(k)=numel(rr)*numel(cc)/numel(A);
            if min(numel(rr),numel(cc))<64 || Overlap(k)<minOverlap
                Status{k}='Недостаточное перекрытие'; continue;
            end
            P=pairStats(A(rr,cc),B(rr,cc)); Q=pairStats(A(rr,cc),W(rr,cc));
            SSIMbefore(k)=P.ssim; SSIMafter(k)=Q.ssim; GCbefore(k)=P.gc; GCafter(k)=Q.gc; MAEbefore(k)=P.mae; MAEafter(k)=Q.mae;
            ds=Q.ssim-P.ssim; dg=Q.gc-P.gc;
            Score(k)=sqrt(Overlap(k))*(0.6*ds+0.4*dg);
            Accepted(k)=k~=1 && ds>=minGain && dg>=minGain;
            if k==1, Status{k}='Исходная модель'; elseif Accepted(k), Status{k}='Критерии пройдены'; else, Status{k}='Недостаточный прирост'; end
        catch ME
            Status{k}=['Ошибка: ' ME.identifier];
        end
    end
    T=table(Model,Overlap,SSIMbefore,SSIMafter,GCbefore,GCafter,MAEbefore,MAEafter,Score,Inliers,ReprojRMSE,Accepted,Status);
    if finalPass, eligible=find(Accepted); else, eligible=find(isfinite(Score)); end
    best=1;
    if ~isempty(eligible)
        [~,p]=max(Score(eligible)); best=eligible(p);
    end
end

function [W,V]=warpChecked(B,H)
    % Проверка отсутствия полюса проективной модели на исходном кадре,
    % сохранения ориентации и разумного диапазона локальных масштабов.
    assert(isequal(size(H),[3 3]) && all(isfinite(H),'all') && abs(H(3,3))>eps,'lab9:BadTransform','Некорректная матрица.');
    H=H/H(3,3); assert(rcond(H)>1e-12,'lab9:BadTransform','Вырожденная матрица.');
    [x,y]=meshgrid(linspace(1,size(B,2),9),linspace(1,size(B,1),9));
    P=[x(:),y(:)]; den=H(3,1)*P(:,1)+H(3,2)*P(:,2)+H(3,3);
    assert(all(den>0.1) || all(den<-.1),'lab9:BadTransform','Полюс проективной модели.');
    Z=mapPoints(H,P); Zx=mapPoints(H,P+[1 0]); Zy=mapPoints(H,P+[0 1]);
    dx=Zx-Z; dy=Zy-Z; jac=dx(:,1).*dy(:,2)-dx(:,2).*dy(:,1);
    assert(all(isfinite(jac)) && all(jac>.15 & jac<6) && all(vecnorm(dx,2,2)<3) && all(vecnorm(dy,2,2)<3), ...
        'lab9:BadTransform','Недопустимое локальное изменение масштаба или ориентации.');
    if max(abs(H-eye(3)),[],'all')<1e-13, W=B; V=true(size(B)); return; end
    tf=projtform2d(H); ref=imref2d(size(B));
    W=imwarp(B,tf,'linear','OutputView',ref,'FillValues',0);
    V=imwarp(ones(size(B)),tf,'linear','OutputView',ref,'FillValues',0)>1-1e-10;
    % Явная проверка обратных координат: исключение экстраполяции и
    % приграничного пиксела даже при особенностях imwarp.
    [xx,yy]=meshgrid(1:size(B,2),1:size(B,1));
    Q=mapPoints(inv(H),[xx(:),yy(:)]);
    inside=all(isfinite(Q),2) & Q(:,1)>=2 & Q(:,1)<=size(B,2)-1 & Q(:,2)>=2 & Q(:,2)<=size(B,1)-1;
    V=V & reshape(inside,size(B));
    V=imerode(V,true(3)); W=clip01(W);
end

function P=mapPoints(H,X)
    Y=H*[double(X),ones(size(X,1),1)]';
    P=(Y(1:2,:)./Y(3,:))';
end

function rect=maxRectangle(V)
    % Максимальный прямоугольник из единиц: гистограмма и монотонный стек.
    [m,n]=size(V); h=zeros(1,n); rect=[]; best=0;
    stack=zeros(1,n+1);
    for i=1:m
        h=(h+1).*double(V(i,:)); ext=[h 0]; top=0;
        for j=1:n+1
            while top>0 && ext(stack(top))>ext(j)
                height=ext(stack(top)); top=top-1;
                if top==0, left=1; else, left=stack(top)+1; end
                area=height*(j-left);
                if area>best, best=area; rect=[i-height+1 i left j-1]; end
            end
            top=top+1; stack(top)=j;
        end
    end
end

function [X,Y]=patchMatches(A,W,V,Hseed)
    % Локальная корреляция шаблонов; поиск около начального приближения.
    [m,n]=size(A); r=9;
    if max(abs(Hseed-eye(3)),[],'all')<1e-10
        s=max(20,min(180,round(.31*min(m,n))));
    else
        s=max(20,min(90,round(.15*min(m,n))));
    end
    pts=round(corner(A,250,'QualityLevel',0.005)); X=zeros(0,2); Y=X;
    for i=1:size(pts,1)
        x=pts(i,1); y=pts(i,2);
        if x-r<1 || x+r>n || y-r<1 || y+r>m, continue; end
        a=A(y-r:y+r,x-r:x+r); if std(a(:))<.025, continue; end
        x1=max(1,x-s-r); x2=min(n,x+s+r); y1=max(1,y-s-r); y2=min(m,y+s+r);
        b=W(y1:y2,x1:x2); v=V(y1:y2,x1:x2);
        if min(size(b))<2*r+1, continue; end
        c=normxcorr2(a,b); c=c(2*r+1:size(b,1),2*r+1:size(b,2));
        good=conv2(double(v),ones(2*r+1),'valid')==(2*r+1)^2;
        c(~good | ~isfinite(c))=-Inf;
        [peak,k]=max(c(:)); if peak<.70, continue; end
        [iy,ix]=ind2sub(size(c),k);
        c(max(1,iy-5):min(end,iy+5),max(1,ix-5):min(size(c,2),ix+5))=-Inf;
        if peak-max(c(:))<.035, continue; end
        match=[x1+ix+r-1,y1+iy+r-1];
        orig=mapPoints(inv(Hseed),match);
        if all(isfinite(orig)), X(end+1,:)=orig; Y(end+1,:)=[x,y]; end
    end
end

function [H,n,e]=robustFit(X,Y,type,tol)
    X=double(X); Y=double(Y); H=[]; n=0; e=NaN;
    if strcmp(type,'affine'), sample=3; else, sample=4; end
    if size(X,1)<8, return; end
    best=false(size(X,1),1); bestE=Inf;
    for k=1:600
        idx=randperm(size(X,1),sample); M=fitModel(X(idx,:),Y(idx,:),type);
        if isempty(M), continue; end
        d=vecnorm(mapPoints(M,X)-Y,2,2); in=isfinite(d) & d<=tol;
        cnt=nnz(in); er=sum(d(in).^2);
        if cnt>nnz(best) || (cnt==nnz(best) && er<bestE), best=in; bestE=er; end
    end
    if nnz(best)<max(8,ceil(.18*size(X,1))), return; end
    for k=1:3
        M=fitModel(X(best,:),Y(best,:),type); if isempty(M), return; end
        d=vecnorm(mapPoints(M,X)-Y,2,2); best=isfinite(d) & d<=tol;
        if nnz(best)<max(8,ceil(.18*size(X,1))), return; end
    end
    % Пространственная распределённость: исключение почти коллинеарных точек.
    Z=Y(best,:)-mean(Y(best,:),1); sv=svd(Z,0);
    if numel(sv)<2 || sv(2)<10 || sv(2)/sv(1)<.08, return; end
    M=fitModel(X(best,:),Y(best,:),type); if isempty(M), return; end
    d=vecnorm(mapPoints(M,X)-Y,2,2); in=isfinite(d) & d<=tol;
    if nnz(in)<max(8,ceil(.18*size(X,1))), return; end
    H=M; n=nnz(in); e=sqrt(mean(d(in).^2));
end

function H=fitModel(X,Y,type)
    H=[]; [X,Tx]=normalizePoints(X); [Y,Ty]=normalizePoints(Y);
    if isempty(Tx) || isempty(Ty), return; end
    if strcmp(type,'affine')
        D=[X ones(size(X,1),1)]; if rank(D)<3, return; end
        M=[(D\Y)' ; 0 0 1];
    else
        x=X(:,1); y=X(:,2); u=Y(:,1); v=Y(:,2); z=zeros(size(x)); o=ones(size(x));
        D=[-x -y -o z z z u.*x u.*y u; z z z -x -y -o v.*x v.*y v];
        if rank(D)<8, return; end
        if size(D,1)<9, [~,~,V]=svd(D); else, [~,~,V]=svd(D,0); end
        M=reshape(V(:,end),3,3)';
    end
    M=Ty\(M*Tx);
    if all(isfinite(M),'all') && abs(M(3,3))>eps && rcond(M)>1e-12, H=M/M(3,3); end
end

function [P,T]=normalizePoints(P)
    c=mean(P,1); d=mean(vecnorm(P-c,2,2)); T=[];
    if d<eps, return; end
    s=sqrt(2)/d; T=[s 0 -s*c(1);0 s -s*c(2);0 0 1]; P=(P-c)*s;
end

function printRegistration(T)
    fprintf('%-24s %7s %8s %8s %8s %8s %5s\n','Model','ROI %','SSIM_b','SSIM_a','GC_b','GC_a','Pass');
    for k=1:height(T)
        fprintf('%-24s %7.2f %8.4f %8.4f %8.4f %8.4f %5d\n',T.Model{k},100*T.Overlap(k),T.SSIMbefore(k),T.SSIMafter(k),T.GCbefore(k),T.GCafter(k),T.Accepted(k));
        if ~isfinite(T.Score(k)), fprintf('  %s\n',T.Status{k}); end
        if T.Inliers(k)>0, fprintf('  Соответствия: %d; RMSE репроекции %.3f пикс.\n',T.Inliers(k),T.ReprojRMSE(k)); end
    end
    fprintf('Критерий выбора: sqrt(доля ROI)*(0.6*deltaSSIM+0.4*deltaGC).\n');
    fprintf('Выбор выполнен по тем же данным; независимая валидация отсутствует.\n');
end
%% Локальные функции
function path=resolveImage(name)
    if isfile(name), path=name; return; end
    [~,base,ext]=fileparts(name);
    if ~isempty(ext), error('lab9:MissingImage','Файл не найден: %s.',name); end
    files=dir([name '.*']);
    allowed={'.jpg','.jpeg','.png','.tif','.tiff','.bmp','.gif','.webp','.avif','.heic','.heif','.jp2'};
    keep=false(size(files));
    for i=1:numel(files)
        [~,b,e]=fileparts(files(i).name);
        keep(i)=~files(i).isdir && strcmpi(b,base) && ismember(lower(e),allowed);
    end
    files=files(keep);
    assert(numel(files)==1,'Для имени %s требуется один однозначно определяемый файл изображения.',name);
    path=fullfile(files(1).folder,files(1).name);
end

function [I,kind]=readGray(path)
    [fmt,head,nbytes]=imageSignature(path);
    [~,base,ext]=fileparts(path);
    fprintf('Файл: %s; размер: %d байт; сигнатура: %s.\n',[base ext],nbytes,fmt);
    fprintf('Начальные байты (HEX): %s\n',strtrim(sprintf('%02X ',head)));
    if nbytes==0
        error('lab9:EmptyImage','Пустой исходный файл: %s.',path);
    end
    if ismember(fmt,{'pdf','html','zip'})
        error('lab9:NotRaster','Файл %s имеет сигнатуру %s, а не поддерживаемого растрового изображения.',path,fmt);
    end
    extFmt=lower(strrep(ext,'.',''));
    if strcmp(extFmt,'jpeg'), extFmt='jpg'; end
    if strcmp(extFmt,'tiff'), extFmt='tif'; end
    if ~strcmp(fmt,'unknown') && ~strcmp(extFmt,fmt)
        fprintf('Несоответствие расширения и сигнатуры: %s / %s.\n',ext,fmt);
    end
    try
        [X,map]=imread(path); % штатное определение по содержимому
    catch firstError
        fprintf('Ошибка автоматического чтения: %s\n',firstError.message);
        if ~strcmp(fmt,'unknown') && ~isempty(imformats(fmt))
            try
                [X,map]=imread(path,fmt); % только формат, подтверждённый сигнатурой
                fprintf('Выполнено чтение с явным форматом %s.\n',fmt);
            catch secondError
                error('lab9:DecodeFailed', ...
                    'Декодирование %s (%s) не выполнено: %s',path,fmt,secondError.message);
            end
        elseif ~strcmp(fmt,'unknown')
            error('lab9:FormatUnavailable', ...
                'Формат %s отсутствует в imformats; декодирование %s невозможно.',fmt,path);
        else
            error('lab9:UnknownFormat', ...
                'Формат %s не определён по сигнатуре. Исходная ошибка: %s',path,firstError.message);
        end
    end
    kind=class(X);
    if ~isempty(map)
        X=ind2rgb(X,map);
        kind=[kind ', indexed'];
    end
    assert(ismatrix(X) || (ndims(X)==3 && size(X,3)==3),'Неподдерживаемый цветовой формат.');
    I=im2double(im2gray(X));
    assert(isreal(I) && all(isfinite(I(:))) && all(I(:)>=0 & I(:)<=1), ...
        'Исходные значения должны принадлежать [0,1] после преобразования im2double.');
end

function [fmt,head,nbytes]=imageSignature(path)
    % Сигнатура проверяется без изменения исходного файла.
    d=dir(path); nbytes=d.bytes;
    fid=fopen(path,'rb');
    if fid<0, error('lab9:FileOpen','Не удалось открыть файл %s.',path); end
    cleanup=onCleanup(@() fclose(fid)); %#ok<NASGU>
    head=fread(fid,64,'*uint8').';
    fmt='unknown';
    if startsBytes(head,[137 80 78 71 13 10 26 10])
        fmt='png';
    elseif startsBytes(head,[255 216 255])
        fmt='jpg';
    elseif startsBytes(head,[73 73 42 0]) || startsBytes(head,[77 77 0 42]) || ...
           startsBytes(head,[73 73 43 0]) || startsBytes(head,[77 77 0 43])
        fmt='tif';
    elseif startsBytes(head,[66 77])
        fmt='bmp';
    elseif startsBytes(head,double('GIF87a')) || startsBytes(head,double('GIF89a'))
        fmt='gif';
    elseif numel(head)>=12 && startsBytes(head,double('RIFF')) && isequal(head(9:12),uint8('WEBP'))
        fmt='webp';
    elseif startsBytes(head,[0 0 0 12 106 80 32 32 13 10 135 10])
        fmt='jp2';
    elseif numel(head)>=12 && isequal(head(5:8),uint8('ftyp'))
        brand=char(head(9:12));
        if ismember(brand,{'avif','avis'}), fmt='avif';
        elseif ismember(brand,{'heic','heix','hevc','hevx'}), fmt='heic';
        elseif ismember(brand,{'mif1','msf1'}), fmt='heif'; end
    elseif startsBytes(head,double('%PDF-'))
        fmt='pdf';
    elseif startsBytes(head,[80 75 3 4])
        fmt='zip';
    else
        probe=lower(strtrim(char(head)));
        if startsWith(probe,'<!doctype html') || startsWith(probe,'<html')
            fmt='html';
        end
    end
    head=head(1:min(16,numel(head)));
end

function tf=startsBytes(head,prefix)
    tf=numel(head)>=numel(prefix) && isequal(head(1:numel(prefix)),uint8(prefix));
end

function C=clip01(I)
    C=min(max(I,0),1);
end

function G=gradmag(I)
    [gx,gy]=gradient(I);
    G=hypot(gx,gy);
end

function newFig(name,sz)
    figure('Name',name,'NumberTitle','off','Color','white','Visible','on', ...
        'Units','pixels','Position',[40 40 sz]);
end

function C=localFusion(A,B,wv,lv,ar,dr)
    % Двумерный сепарабельный DWT с периодической индексацией.
    % Симметричное дополнение применяется только до кратности 2^lv.
    sz=size(A); pad=mod(-sz,2^lv);
    A=padarray(A,pad,'symmetric','post'); B=padarray(B,pad,'symmetric','post');
    [lo,hi,rlo,rhi]=filterBank(wv);
    H=cell(lv,1); V=H; D=H; SY=H; SX=H;
    for k=1:lv
        [AY,SY{k}]=bankMatrix(size(A,1),lo,hi,rlo,rhi);
        [AX,SX{k}]=bankMatrix(size(A,2),lo,hi,rlo,rhi);
        TA=AY*A*AX'; TB=AY*B*AX';
        m=size(A,1)/2; n=size(A,2)/2;
        H{k}=combine(TA(1:m,n+1:end),TB(1:m,n+1:end),dr);
        V{k}=combine(TA(m+1:end,1:n),TB(m+1:end,1:n),dr);
        D{k}=combine(TA(m+1:end,n+1:end),TB(m+1:end,n+1:end),dr);
        A=TA(1:m,1:n); B=TB(1:m,1:n);
    end
    C=combine(A,B,ar);
    for k=lv:-1:1
        C=SY{k}*[C H{k}; V{k} D{k}]*SX{k}';
    end
    C=C(1:sz(1),1:sz(2));
end

function C=combine(A,B,rule)
    switch rule
        case 'mean', C=(A+B)/2;
        case 'max', C=B; m=abs(A)>=abs(B); C(m)=A(m);
        case 'min', C=B; m=abs(A)<=abs(B); C(m)=A(m);
        otherwise, error('Неизвестное правило слияния.');
    end
end

function [A,S]=bankMatrix(n,lo,hi,rlo,rhi)
    A=[periodicMatrix(n,fliplr(lo)); periodicMatrix(n,fliplr(hi))];
    S=[periodicMatrix(n,rlo)' periodicMatrix(n,rhi)'];
end

function M=periodicMatrix(n,f)
    L=numel(f); k=(0:n/2-1)'; j=0:L-1;
    rows=repmat(k+1,1,L);
    cols=mod(2*k+j+1-L/2,n)+1;
    vals=repmat(f,n/2,1);
    M=sparse(rows(:),cols(:),vals(:),n/2,n);
end

function [lo,hi,rlo,rhi]=filterBank(wv)
    % Коэффициенты стандартных банков; знаки ВЧ определены через QMF.
    switch wv
        case 'haar'
            lo=[1 1]/sqrt(2); rlo=fliplr(lo);
        case 'db2'
            lo=[-0.12940952255126037 0.2241438680420134 0.8365163037378079 0.4829629131445341];
            rlo=fliplr(lo);
        case 'sym4'
            lo=[-0.07576571478927333 -0.02963552764599851 0.49761866763201545 ...
                0.8037387518059161 0.29785779560527736 -0.09921954357684722 ...
                -0.012603967262037833 0.0322231006040427];
            rlo=fliplr(lo);
        case 'bior3.5'
            lo=[-0.013810679320049757 0.04143203796014927 0.052480581416189075 ...
                -0.26792717880896527 -0.07181553246425873 0.966747552403483 ...
                0.966747552403483 -0.07181553246425873 -0.26792717880896527 ...
                0.052480581416189075 0.04143203796014927 -0.013810679320049757];
            rlo=[0 0 0 0 0.1767766952966369 0.5303300858899106 ...
                0.5303300858899106 0.1767766952966369 0 0 0 0];
        otherwise, error('Неизвестный вейвлет: %s.',wv);
    end
    alt=(-1).^(0:numel(lo)-1);
    hi=-alt.*rlo; rhi=alt.*lo;
end
