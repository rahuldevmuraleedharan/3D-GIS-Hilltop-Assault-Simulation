function T = loadGeoTerrain(matFile, aoSizeMeters)
    if nargin <1, matFile = 'Imported_GeoTIFF.mat';
    end
    if nargin <2, aoSizeMeters = 600;
    end
    S= load(matFile);
    vars=fieldnames(S);
 % 1. Auto-detect 2D elevation raster and Map Reference object
     Zraw = [];
    R =[];
    for i =1:numel(vars)
        v = S.(vars{i});
        if isnumeric(v) && ndims(v) == 2 && numel(v) >100 && isempty(Zraw)
            Zraw =double(v);
            T.elevVarName = vars{i};
        elseif (isobject(v)||isstruct(v)) && isempty(R)
            if isprop(v, 'LatitudeLimits') || isfield(v,'LatitudeLimits') || isprop(v,'XWorldLimits') || isfield(v,'XWorldLimits')
                R=v;
                T.refVarName = vars{i};
            end
        end
    end
    assert(~isempty(Zraw), 'Could not find a 2D elevation matrix in %s', matFile);
    Zraw(Zraw < -500 | Zraw > 9000) = NaN;
    if any(isnan(Zraw(:)))
        Zraw = fillmissing(Zraw, 'nearest');
    end
    [nRows, nCols] = size(Zraw);
% 2. Build metric coordinate axes (meters) from GIS reference
    if ~isempty(R) && (isprop(R,'LatitudeLimits') || isfield(R,'LatitudeLimits'))
        latLim = R.LatitudeLimits;
        lonLim = R.LongitudeLimits;
        meanLat = mean(latLim);
        latVec = linspace(latLim(2), latLim(1), nRows); % North to South
        lonVec = linspace(lonLim(1), lonLim(2), nCols); % West to East
        yFull  = (latVec - meanLat) * 111320;
        xFull  = (lonVec - mean(lonLim)) * 111320 * cosd(meanLat);
        T.geoInfo = sprintf('Lat [%.4f, %.4f], Lon [%.4f, %.4f]', ...
            latLim(1), latLim(2), lonLim(1), lonLim(2));
    else
        xFull = (0:nCols-1) * 30; xFull = xFull - mean(xFull);
        yFull = (nRows-1:-1:0) * 30; yFull = yFull - mean(yFull);
        T.geoInfo = 'Local Metric Grid';
    end
    if yFull(1) > yFull(end)
        yFull = fliplr(yFull);
        Zraw  = flipud(Zraw);
    end
    [Xfull, Yfull] = meshgrid(xFull, yFull);

% 3. Locate highest hilltop peak (avoiding outer 15% border so AO fits cleanly)
    rPad = max(1, round(0.15 * nRows));
    cPad = max(1, round(0.15 * nCols));
    Zinner = Zraw(rPad:end-rPad, cPad:end-cPad);
    [maxElev, linIdx] = max(Zinner(:));
    [rPeak, cPeak] = ind2sub(size(Zinner), linIdx);
    rPeak = rPeak + rPad - 1;
    cPeak = cPeak + cPad - 1;
    xPeak = xFull(cPeak);
    yPeak = yFull(rPeak);

% 4. Extract tactical AO centered on the summit (resampled to 85x85 for smooth 3D)
    fullSpanX = abs(xFull(end) - xFull(1));
    fullSpanY = abs(yFull(end) - yFull(1));
    aoHalf = min([aoSizeMeters/2, fullSpanX/2 - 1, fullSpanY/2 - 1]);
    T.size = 2 * aoHalf;
    T.N = 85;
    xLocal = linspace(-aoHalf, aoHalf, T.N);
    yLocal = linspace(-aoHalf, aoHalf, T.N);
    [T.X, T.Y] = meshgrid(xLocal, yLocal);
    T.dx = xLocal(2) - xLocal(1);

    T.Z = interp2(Xfull, Yfull, Zraw, xPeak + T.X, yPeak + T.Y, 'linear');
    T.Z = fillmissing(T.Z, 'nearest');
    T.minElev = min(T.Z(:));
    T.maxElev = max(T.Z(:));

% 5. Real GIS slope gradient (tan(theta) and degrees)
    [dZdx, dZdy] = gradient(T.Z, T.dx, T.dx);
    T.slopeMag = sqrt(dZdx.^2 + dZdy.^2);
    T.slopeDeg = atand(T.slopeMag);

    T.getZ     = @(xq, yq) interp2(T.X, T.Y, T.Z, xq, yq, 'linear', T.minElev);
    T.getSlope = @(xq, yq) interp2(T.X, T.Y, T.slopeMag, xq, yq, 'linear', 0);

% 6. Place 4 Red Bunkers around the real hilltop crest (Total = 10 Red soldiers)
    bR = 0.06 * T.size; % ~36m off peak crest
    bPos = [-bR,  bR;   % R1-NW (3 soldiers)
             bR,  bR;   % R2-NE (2 soldiers)
             bR, -bR;   % R3-SE (3 soldiers)
            -bR, -bR];  % R4-SW (2 soldiers)
    T.bunkers.x = bPos(:,1);
    T.bunkers.y = bPos(:,2);
    T.bunkers.z = T.getZ(bPos(:,1), bPos(:,2)) + 2.5;
    T.bunkers.troops = [3; 2; 3; 2];
    T.bunkers.names  = {'R1-NW','R2-NE','R3-SE','R4-SW'};

% 7. Concentric Perimeter Defenses (Barbed Wire + Minefield Belt)
    T.wireRadius = 0.11 * T.size;   % ~66m radius
    T.mineInnerR = 0.135 * T.size;  % ~81m inner radius
    T.mineOuterR = 0.18 * T.size;   % ~108m outer radius

    fprintf('=== GIS TERRAIN LOADED ===\n');
    fprintf('Raster: %dx%d (%s) | %s\n', nRows, nCols, T.elevVarName, T.geoInfo);
    fprintf('Full Span: %.0fm x %.0fm | Tactical AO: %.0fm x %.0fm\n', fullSpanX, fullSpanY, T.size, T.size);
    fprintf('Summit Elev: %.1fm | AO Range: %.1fm to %.1fm | Max Slope: %.1f deg\n', ...
        maxElev, T.minElev, T.maxElev, max(T.slopeDeg(:)));
end