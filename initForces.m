function F = initForces(T, scenarioName, numArtySalvos, attackDirDeg)
% INITFORCES Initializes 10 Red defenders (4 bunkers), 30 Blue attackers and Rear Artillery with selectable scenario
    if nargin < 2, scenarioName = 'dso'; end
    if nargin < 3
        if contains(lower(scenarioName), 'noarty'), numArtySalvos = 0; else, numArtySalvos = 15; end
    end
    if nargin < 4, attackDirDeg = 270; end % Default South for frontal, rotates multi-axis too

    F.scenario = lower(scenarioName);
    F.attackDirDeg = attackDirDeg;

    
    % 1. RED FORCE: 1 Section = 10 Soldiers across 4 Hilltop Bunkers
    
    F.red.n = 10;
    F.red.bunkerId = [1; 1; 1;  2; 2;  3; 3; 3;  4; 4]; % 3+2+3+2 = 10
    F.red.x = T.bunkers.x(F.red.bunkerId) + randn(10,1)*2.5;
    F.red.y = T.bunkers.y(F.red.bunkerId) + randn(10,1)*2.5;
    F.red.z = T.getZ(F.red.x, F.red.y) + 2.5;
    F.red.hp = 100 * ones(10,1);
    F.red.alive = true(10,1);
    F.red.suppressedTimer = zeros(10,1);

    F.bunkers.intact   = true(4,1);
    F.bunkers.captured = false(4,1);

   
    % 2. BLUE FORCE: 1 Platoon = 30 Soldiers
    
    F.blue.n = 30;
    F.blue.x = zeros(30,1);
    F.blue.y = zeros(30,1);
    F.blue.role = cell(30,1);
    F.blue.axisId = zeros(30,1);
    F.blue.targetBunker = zeros(30,1);
    F.blue.isBreacher = false(30,1);
    F.blue.holdDist = zeros(30,1);

    Rstart = 0.42 * T.size; % ~252m outer perimeter ring

    % Helper: nearest bunker to any (x,y) point
    nearestBunker = @(xp, yp) arrayfun(@(k) getNearestB(T, xp(k), yp(k)), (1:numel(xp))');

    if startsWith(F.scenario, 'frontal')
        % Single-Axis Frontal Assault from chosen compass direction
        ang = deg2rad(linspace(attackDirDeg - 12, attackDirDeg + 12, 30))';
        rJitter = Rstart + linspace(-15, 15, 30)';
        F.blue.x = rJitter .* cos(ang);
        F.blue.y = rJitter .* sin(ang);
        F.blue.axisId(:) = 2;
        F.blue.role(:) = {sprintf('Frontal Assault (%d deg)', round(attackDirDeg))};
        F.blue.targetBunker = nearestBunker(F.blue.x, F.blue.y);
        F.blue.isBreacher(:) = false; % No dedicated breachers in frontal charge

    elseif strcmp(F.scenario, 'random')
        % Randomized 360-degree Placement Around the Mountain
        ang = 2*pi*rand(30,1);
        rRand = Rstart + (rand(30,1) - 0.5) * 40;
        F.blue.x = rRand .* cos(ang);
        F.blue.y = rRand .* sin(ang);
        % Assign each soldier to quadrant axis (1..4) based on their random angle
        F.blue.axisId = min(4, floor(ang / (pi/2)) + 1);
        F.blue.role(:) = {'Random Scatter Assault'};
        F.blue.targetBunker = nearestBunker(F.blue.x, F.blue.y);
        % Assign 1 breacher per quadrant if any soldier landed there
        for q = 1:4
            qIdx = find(F.blue.axisId == q, 1, 'first');
            if ~isempty(qIdx)
                F.blue.isBreacher(qIdx) = true;
                F.blue.role{qIdx} = 'Random Scatter (Breacher)';
            end
        end

    else
        % Multi-Axis 4-Element Plan (Coordinated / GWO / DSO)
        % Rotates cleanly relative to chosen primary Attack Direction
        rotOffset = attackDirDeg - 135; % Default main axis at NW (135 deg)

        % Element 1: Overwatch / Fire Base (Soldiers 1..8)
        idx = 1:8;
        ang = deg2rad(linspace(205, 228, numel(idx)) + rotOffset)';
        F.blue.x(idx) = Rstart * cos(ang);
        F.blue.y(idx) = Rstart * sin(ang);
        F.blue.axisId(idx) = 1;
        F.blue.role(idx) = {'Overwatch (Fire Base)'};
        F.blue.targetBunker(idx) = nearestBunker(F.blue.x(idx), F.blue.y(idx));
        F.blue.holdDist(idx) = 155;

        % Element 2: Main Assault + 2 Breachers (Soldiers 9..18)
        idx = 9:18;
        ang = deg2rad(linspace(122, 148, numel(idx)) + rotOffset)';
        F.blue.x(idx) = Rstart * cos(ang);
        F.blue.y(idx) = Rstart * sin(ang);
        F.blue.axisId(idx) = 2;
        F.blue.role(idx) = {'Main Assault'};
        F.blue.targetBunker(idx) = nearestBunker(F.blue.x(idx), F.blue.y(idx));
        F.blue.isBreacher(9:10) = true;
        F.blue.role(9:10) = {'Main Assault (Breacher)'};

        % Element 3: Flanking Element + 1 Breacher (Soldiers 19..26)
        idx = 19:26;
        ang = deg2rad(linspace(22, 48, numel(idx)) + rotOffset)';
        F.blue.x(idx) = Rstart * cos(ang);
        F.blue.y(idx) = Rstart * sin(ang);
        F.blue.axisId(idx) = 3;
        F.blue.role(idx) = {'Flanking Element'};
        F.blue.targetBunker(idx) = nearestBunker(F.blue.x(idx), F.blue.y(idx));
        F.blue.isBreacher(19) = true;
        F.blue.role(19) = {'Flanking (Breacher)'};

        % Element 4: Platoon Reserve (Soldiers 27..30)
        idx = 27:30;
        ang = deg2rad(linspace(155, 170, numel(idx)) + rotOffset)';
        F.blue.x(idx) = (Rstart + 22) * cos(ang);
        F.blue.y(idx) = (Rstart + 22) * sin(ang);
        F.blue.axisId(idx) = 4;
        F.blue.role(idx) = {'Platoon Reserve'};
        F.blue.targetBunker(idx) = nearestBunker(F.blue.x(idx), F.blue.y(idx));
    end

    F.blue.z = T.getZ(F.blue.x, F.blue.y) + 2.0;
    F.blue.hp = 100 * ones(30,1);
    F.blue.stamina = ones(30,1);
    F.blue.alive = true(30,1);
    F.blue.status = repmat({'Advancing'}, 30, 1);
    F.blue.wireTimer = zeros(30,1);
    F.blue.mineChecked = false(30,1);

    % 3. REAR ARTILLERY BATTERY
   
    artyAng = deg2rad(attackDirDeg);
    F.arty.originX = max(-0.48*T.size, min(0.48*T.size, 0.52*T.size * cos(artyAng)));
    F.arty.originY = max(-0.48*T.size, min(0.48*T.size, 0.52*T.size * sin(artyAng)));
    F.arty.originZ = T.getZ(F.arty.originX, F.arty.originY) + 5;
    F.arty.totalSalvos = numArtySalvos;
    F.arty.salvosFired = 0;
    F.arty.nextFireTime = 12;
    F.arty.cooldown = 14;
    F.arty.blastRadius = 32;
    F.arty.lastArc = [];
    F.arty.impactPos = [];

    F.obstacles.wireBreached    = false(4,1);
    F.obstacles.wireProgress    = zeros(4,1);
    F.obstacles.mineLaneCleared = false(4,1);
end

function bIdx = getNearestB(T, x, y)
    [~, bIdx] = min(hypot(T.bunkers.x - x, T.bunkers.y - y));
end