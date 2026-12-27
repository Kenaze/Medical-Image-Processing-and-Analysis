%% Лабораторная работа № 9. Слияние изображений в MATLAB
% MATLAB R2026b Update 2. Совместимость с make_report.m 2.0.
% Редакция 1.1: предварительная диагностика форматов исходных файлов.
% Источник задания: лабораторная работа № 9, разделы 4–5, с. 13–14.
clc;
clear;
close all;

%% 1. Параметры и исходные данные
file1 = 'Variant_07_Im_01.png';  % Имя файла с расширением или без него
file2 = 'Variant_07_Im_02.png';
backend = 'auto';                % auto | wfusimg | local
maxSide = 1024;                  % Предельная длина стороны
wavelets = {'haar','db2','sym4','bior3.5'};
levels = [3 5];
rules = {'mean','mean'; 'max','min'};
ruleNames = {'mean-mean','max-min'};
outDir = 'lab9_results';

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
fprintf('Геометрическая регистрация не выполнялась. Совпадение размеров не означает совпадения объектов.\n');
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

newFig('Исходные кадры: montage',[1100 620]);
imshowpair(A,B,'montage','Scaling','none');
title('Исходные кадры: 1 (слева), 2 (справа)');
newFig('Исходные кадры: наложение',[800 650]);
imshowpair(A,B,'falsecolor','Scaling','none');
title('Цветовое наложение исходных кадров');
newFig('Различия исходных кадров',[1000 550]);
subplot(1,2,1); imshow(abs(A-B),[0 1]); colorbar; title('|I_1 - I_2|');
subplot(1,2,2); histogram(A(:),0:1/64:1,'DisplayStyle','stairs','LineWidth',1.5); hold on;
histogram(B(:),0:1/64:1,'DisplayStyle','stairs','LineWidth',1.5); hold off;
legend('Кадр 1','Кадр 2','Location','best'); xlabel('Яркость'); ylabel('Число пикселей'); title('Распределение яркости');
fprintf('\n2. Характеристики исходных кадров\n');
fprintf('Средняя абсолютная разность: %.6f; SSIM: %.4f.\n',mean(abs(A(:)-B(:))),ssim(A,B,'DynamicRange',1));
GA = gradmag(A); GB = gradmag(B);
% Маски локальных деталей с преимуществом одного из двух кадров.
MA = GA>1.25*GB & GA>0.01;
MB = GB>1.25*GA & GB>0.01;
fprintf('Площадь масок преимущественных градиентов: кадр 1 %.2f%%; кадр 2 %.2f%%.\n',100*mean(MA(:)),100*mean(MB(:)));
for k = 1:2
    if k==1, I=A; G=GA; else, I=B; G=GB; end
    fprintf('Кадр %d: средняя яркость %.4f; СКО %.4f; средний градиент %.5f.\n',k,mean(I(:)),std(I(:),1),mean(G(:)));
    fprintf('  Тени (I<=0.1): %.2f%%; света (I>=0.9): %.2f%%.\n',100*mean(I(:)<=0.1),100*mean(I(:)>=0.9));
end

%% 3. Слияние: полный факторный эксперимент 4 x 2 x 2
% max/min выбирают исходный коэффициент по модулю, сохраняя знак.
n = numel(wavelets)*numel(levels)*size(rules,1);
F = cell(numel(wavelets),numel(levels),size(rules,1));
raw = F;
Wavelet = cell(n,1); Rule = cell(n,1); Level = zeros(n,1);
Mean = zeros(n,1); SD = Mean; Entropy = Mean; Gradient = Mean;
SSIM1 = Mean; SSIM2 = Mean; ClipPct = Mean; Seconds = Mean;
DetailError1 = nan(n,1); DetailError2 = nan(n,1);
meanCheck = zeros(numel(wavelets),numel(levels));
idx = 0;
fprintf('\n3. Экспериментальные параметры и результаты\n');
fprintf('Правила: mean-mean и max-min; глубина: 3 и 5.\n');
fprintf('Число экспериментов: %d.\n',n);
for w = 1:numel(wavelets)
    for l = 1:numel(levels)
        for r = 1:size(rules,1)
            idx=idx+1;
            wv=wavelets{w}; lv=levels(l);
            t=tic;
            if strcmp(engine,'wfusimg')
                R = wfusimg(A,B,wv,lv,rules{r,1},rules{r,2});
            else
                R = localFusion(A,B,wv,lv,rules{r,1},rules{r,2});
            end
            Seconds(idx)=toc(t);
            assert(isequal(size(R),size(A)) && isreal(R) && all(isfinite(R(:))), ...
                'Некорректный результат слияния.');
            raw{w,l,r}=R;
            ClipPct(idx)=100*mean(R(:)<-1e-10 | R(:)>1+1e-10);
            C=clip01(R); F{w,l,r}=C;
            Wavelet{idx}=wv; Level(idx)=lv; Rule{idx}=ruleNames{r};
            Mean(idx)=mean(C(:)); SD(idx)=std(C(:),1);
            Entropy(idx)=entropy(im2uint8(C));
            GC=gradmag(C); Gradient(idx)=mean(GC(:));
            SSIM1(idx)=ssim(C,A,'DynamicRange',1); SSIM2(idx)=ssim(C,B,'DynamicRange',1);
            if any(MA(:)), DetailError1(idx)=mean(abs(GC(MA)-GA(MA))); end
            if any(MB(:)), DetailError2(idx)=mean(abs(GC(MB)-GB(MB))); end
            if r==1
                D=R-(A+B)/2;
                meanCheck(w,l)=max(abs(D(:)));
            end
            name=sprintf('%s_L%d_%s.png',strrep(wv,'.','p'),lv,ruleNames{r});
            imwrite(im2uint16(C),fullfile(outDir,name));
        end
    end
end
metrics=table(Wavelet,Level,Rule,Mean,SD,Entropy,Gradient,SSIM1,SSIM2,ClipPct,DetailError1,DetailError2,Seconds);
writetable(metrics,fullfile(outDir,'fusion_metrics.csv'));
fprintf('Показатели рассчитаны по ограниченным диапазоном [0,1] результатам.\n');
fprintf('H: энтропия (бит, 256 уровней); G: средний модуль градиента.\n');
fprintf('E1/E2: ошибка модуля градиента в масках MA/MB; меньше — ближе к соответствующему кадру.\n');
fprintf('NaN: маска пуста. Out%%: доля выхода за [0,1] до ограничения (допуск 1e-10).\n');
fprintf('%-8s %2s %-9s %6s %6s %6s %7s %6s %6s %6s\n','Wavelet','L','Rule','Mean','SD','H','G','SSIM1','SSIM2','Out%');
for k=1:n
    fprintf('%-8s %2d %-9s %6.3f %6.3f %6.3f %7.4f %6.3f %6.3f %6.2f\n', ...
        Wavelet{k},Level(k),Rule{k},Mean(k),SD(k),Entropy(k),Gradient(k),SSIM1(k),SSIM2(k),ClipPct(k));
end
fprintf('\n%-8s %2s %-9s %10s %10s %9s\n','Wavelet','L','Rule','E1','E2','Time(s)');
for k=1:n
    fprintf('%-8s %2d %-9s %10.5f %10.5f %9.4f\n',Wavelet{k},Level(k),Rule{k},DetailError1(k),DetailError2(k),Seconds(k));
end

%% 4. Основные результаты: db2, lv=5
w0=find(strcmp(wavelets,'db2')); l0=find(levels==5);
xfusmean=F{w0,l0,1}; xfusmaxmin=F{w0,l0,2};
iMean=find(strcmp(Wavelet,'db2') & Level==5 & strcmp(Rule,'mean-mean'));
iMax=find(strcmp(Wavelet,'db2') & Level==5 & strcmp(Rule,'max-min'));
newFig('Основное сравнение',[1000 850]);
subplot(2,2,1); imshow(A,[0 1]); title('Кадр 1');
subplot(2,2,2); imshow(B,[0 1]); title('Кадр 2');
subplot(2,2,3); imshow(xfusmean,[0 1]); title('db2, L=5: mean-mean');
subplot(2,2,4); imshow(xfusmaxmin,[0 1]); title('db2, L=5: max-min');
sgtitle('Слияние изображений: основные результаты');
newFig('Результаты: montage',[1100 620]);
imshowpair(xfusmean,xfusmaxmin,'montage','Scaling','none');
title('db2, L=5: mean-mean (слева), max-min (справа)');
newFig('Результаты: наложение',[800 650]);
imshowpair(xfusmean,xfusmaxmin,'falsecolor','Scaling','none');
title('Цветовое наложение двух результатов слияния');
newFig('Наложение с исходными кадрами',[1050 850]);
for r=1:2
    C=F{w0,l0,r};
    subplot(2,2,2*r-1); imshowpair(A,C,'falsecolor','Scaling','none'); title([ruleNames{r} ' / кадр 1']);
    subplot(2,2,2*r); imshowpair(B,C,'falsecolor','Scaling','none'); title([ruleNames{r} ' / кадр 2']);
end
sgtitle('Сопоставление результатов с исходными кадрами');

%% 5. Сравнение вейвлетов и глубины
for r=1:2
    newFig(['Серия ' ruleNames{r}],[1450 820]);
    for l=1:numel(levels)
        for w=1:numel(wavelets)
            subplot(numel(levels),numel(wavelets),(l-1)*numel(wavelets)+w);
            imshow(F{w,l,r},[0 1]); title(sprintf('%s, L=%d',wavelets{w},levels(l)));
        end
    end
    sgtitle(['Влияние вейвлета и глубины: ' ruleNames{r}]);
end
newFig('Маски локальных деталей и различий',[1100 800]);
subplot(2,2,1); imshow(MA); title('Преимущественные градиенты кадра 1');
subplot(2,2,2); imshow(MB); title('Преимущественные градиенты кадра 2');
subplot(2,2,3); imshow(abs(xfusmean-xfusmaxmin),[0 1]); colorbar; title('Модуль разности результатов');
subplot(2,2,4); imshow(raw{w0,l0,2}<-1e-10 | raw{w0,l0,2}>1+1e-10); title('max-min: выход за диапазон');
sgtitle('Локальные различия и потенциальные искажения');

% Фрагмент с максимальной средней разностью исходных кадров.
difference=abs(A-B);
patchSize=min([128,target]);
score=conv2(ones(patchSize,1)/patchSize,ones(1,patchSize)/patchSize,difference,'valid');
[~,p]=max(score(:)); [row,col]=ind2sub(size(score),p);
rr=row:row+patchSize-1; cc=col:col+patchSize-1;
newFig('Локальное сравнение',[1000 850]);
P={A,B,xfusmean,xfusmaxmin}; names={'Кадр 1','Кадр 2','mean-mean','max-min'};
for k=1:4
    subplot(2,2,k); imshow(P{k}(rr,cc),[0 1],'InitialMagnification','fit'); title(names{k});
end
sgtitle(sprintf('Фрагмент максимальных различий: x=%d, y=%d, %d x %d',col,row,patchSize,patchSize));

newFig('Численные показатели',[1250 850]);
subplot(2,2,1); bar(reshape(Gradient,2,[])'); ylabel('Средний градиент'); title('Контраст локальных перепадов');
legend(ruleNames,'Location','best'); xticks(1:n/2); xticklabels(groupLabels(wavelets,levels,1:n/2)); xtickangle(30); grid on;
subplot(2,2,2); bar([SSIM1 SSIM2]); title('Структурное сходство'); ylabel('SSIM'); legend('Кадр 1','Кадр 2','Location','best'); xlabel('Номер эксперимента'); grid on;
subplot(2,2,3); bar(reshape(ClipPct,2,[])'); title('Выход за диапазон до ограничения'); ylabel('Доля, %'); xlabel('Пара вейвлет / уровень'); grid on;
subplot(2,2,4); bar([DetailError1 DetailError2]); title('Ошибка преимущественных градиентов'); ylabel('Средняя абсолютная ошибка'); xlabel('Номер эксперимента'); legend('Кадр 1','Кадр 2','Location','best'); grid on;
sgtitle('Сравнительная оценка 16 экспериментов');

%% 6. Анализ и заключение по фактическим значениям
fprintf('\n4. Основной эксперимент: db2, L=5\n');
fprintf('mean-mean: G=%.6f; H=%.4f; SSIM1=%.4f; SSIM2=%.4f.\n',Gradient(iMean),Entropy(iMean),SSIM1(iMean),SSIM2(iMean));
fprintf('max-min:   G=%.6f; H=%.4f; SSIM1=%.4f; SSIM2=%.4f.\n',Gradient(iMax),Entropy(iMax),SSIM1(iMax),SSIM2(iMax));
fprintf('Изменение среднего градиента (max-min минус mean-mean): %+.6f.\n',Gradient(iMax)-Gradient(iMean));
fprintf('Изменение ошибки E1: %+.6f; E2: %+.6f.\n',DetailError1(iMax)-DetailError1(iMean),DetailError2(iMax)-DetailError2(iMean));
fprintf('Выход за диапазон: mean-mean %.3f%%; max-min %.3f%%.\n',ClipPct(iMean),ClipPct(iMax));
fprintf('Проверка линейности mean-mean: максимальное отклонение от (I1+I2)/2: %.3e.\n',max(meanCheck(:)));
if max(meanCheck(:))<1e-8
    fprintf('Усреднение всех коэффициентов эквивалентно попиксельному усреднению с численной погрешностью.\n');
else
    fprintf('Обнаружено отклонение от ожидаемой линейности; требуется проверка механизма расчёта.\n');
end
fprintf('\n5. Влияние глубины и семейства вейвлета\n');
for r=1:2
    fprintf('%s: RMSE между L=3 и L=5.\n',ruleNames{r});
    for w=1:numel(wavelets)
        d=F{w,1,r}-F{w,2,r};
        fprintf('  %s: %.6f.\n',wavelets{w},sqrt(mean(d(:).^2)));
    end
    fprintf('%s: RMSE относительно db2 при L=5.\n',ruleNames{r});
    for w=1:numel(wavelets)
        d=F{w,2,r}-F{w0,2,r};
        fprintf('  %s: %.6f.\n',wavelets{w},sqrt(mean(d(:).^2)));
    end
end
[~,ig]=max(Gradient); [~,is]=max(min(SSIM1,SSIM2));
fprintf('\n6. Заключение\n');
fprintf('Максимальный средний градиент: %s, L=%d, %s (%.6f).\n',Wavelet{ig},Level(ig),Rule{ig},Gradient(ig));
fprintf('Максимум минимального SSIM к двум кадрам: %s, L=%d, %s (%.4f).\n',Wavelet{is},Level(is),Rule{is},min(SSIM1(is),SSIM2(is)));
if Gradient(iMax)>Gradient(iMean)+1e-8
    fprintf('При max-min средний градиент выше, чем при mean-mean.\n');
elseif Gradient(iMax)<Gradient(iMean)-1e-8
    fprintf('При max-min средний градиент ниже, чем при mean-mean.\n');
else
    fprintf('Средние градиенты основных результатов практически совпадают.\n');
end
for k=1:2
    if k==1, err=DetailError1; else, err=DetailError2; end
    if isnan(err(iMean)) || isnan(err(iMax))
        fprintf('Кадр %d: маска преимущественных градиентов пуста.\n',k);
    elseif err(iMax)<err(iMean)-1e-8
        fprintf('Кадр %d: при max-min ошибка преимущественных градиентов ниже.\n',k);
    elseif err(iMax)>err(iMean)+1e-8
        fprintf('Кадр %d: при max-min ошибка преимущественных градиентов выше.\n',k);
    else
        fprintf('Кадр %d: ошибки преимущественных градиентов практически совпадают.\n',k);
    end
end
fprintf('Правило min выбирает детали меньшего модуля; усиление контрастных деталей не гарантировано.\n');
fprintf('SSIM и градиентные оценки не устанавливают полноту сохранения информации.\n');
fprintf('Эталон отсутствует; единый объективно лучший результат не установлен.\n');
fprintf('Отсутствие разрывов, артефактов и искажений текстуры численно не подтверждено.\n');
fprintf('Визуальная оценка пространственного соответствия и локальных деталей остаётся отдельным этапом.\n');
if strcmp(engine,'local')
    fprintf('Ограничение работы: выполнен резервный DWT, а не обязательный вызов wfusimg.\n');
end

%% 7. Сохранение результатов; PDF формируется отдельным make_report.m
save(fullfile(outDir,'fusion_data.mat'),'img1','img2','F','raw','metrics', ...
    'wavelets','levels','rules','engine','meanCheck','MA','MB','xfusmean','xfusmaxmin','file1','file2');
% Иллюстрации для самостоятельного использования. Все Figure остаются открытыми.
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
fprintf('Сохранено изображений слияния: %d; графических результатов: %d.\n',n,numel(figs));
fprintf('Каталог результатов: %s.\n',outDir);
drawnow;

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

function labels=groupLabels(waves,lev,indices)
    labels=cell(numel(waves)*numel(lev),1); k=0;
    for w=1:numel(waves)
        for l=1:numel(lev)
            k=k+1; labels{k}=sprintf('%s/%d',waves{w},lev(l));
        end
    end
    labels=labels(indices);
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
