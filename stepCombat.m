function [F, events, outcome] = stepCombat(T, F, dt, simTime)
% STEPCOMBAT Executes one combat adjudication tick (Artillery, Red fire, Blue fire, bunker capture, and Blue/Red victory conditions).

    if nargin < 5; end
    events = {};
    outcome = 'ONGOING';
    F.arty.lastArc = [];
    F.arty.impactPos = [];

    % Decay Red suppression timers
    F.red.suppressedTimer = max(0, F.red.suppressedTimer - dt);

   
    % 1. REAR ARTILLERY ("Arty") SALVO
    activeBunkers = find(~F.bunkers.captured);
    if F.arty.salvosFired < F.arty.totalSalvos && simTime >= F.arty.nextFireTime && ~isempty(activeBunkers)
        % Pick an active bunker where no alive Blue soldier is within 35m (safety lift)
        targetB = [];
        aliveBlue = find(F.blue.alive);
        for b = activeBunkers'
            if isempty(aliveBlue)
                break;
            end
            minBlueDist = min(hypot(F.blue.x(aliveBlue) - T.bunkers.x(b), ...
                                    F.blue.y(aliveBlue) - T.bunkers.y(b)));
            if minBlueDist > 35
                targetB = b;
                break;
            end
        end

        if ~isempty(targetB)
            F.arty.salvosFired = F.arty.salvosFired + 1;
            F.arty.nextFireTime = simTime + F.arty.cooldown;

            % Shell impact with realistic dispersion (+/- 10m)
            ix = T.bunkers.x(targetB) + randn()*7;
            iy = T.bunkers.y(targetB) + randn()*7;
            iz = T.getZ(ix, iy);
            F.arty.impactPos = [ix, iy, iz];

            % Parabolic 3D trajectory arc for visualization
            s = linspace(0, 1, 25)';
            ax = F.arty.originX + s*(ix - F.arty.originX);
            ay = F.arty.originY + s*(iy - F.arty.originY);
            az = F.arty.originZ + s*(iz - F.arty.originZ) + 140 * sin(pi*s);
            F.arty.lastArc = [ax, ay, az];

            % Apply suppression & bunker-reduced blast damage to nearby Red
            hits = 0;
            for r = 1:F.red.n
                if ~F.red.alive(r), continue; end
                d = hypot(F.red.x(r) - ix, F.red.y(r) - iy);
                if d <= F.arty.blastRadius
                    F.red.suppressedTimer(r) = max(F.red.suppressedTimer(r), 14);
                    coverScale = 0.28; % Overhead bunker cover protects from most shrapnel
                    if ~F.bunkers.intact(F.red.bunkerId(r)), coverScale = 0.65; end
                    dmg = (1 - d/F.arty.blastRadius) * 60 * coverScale * (0.6 + 0.8*rand());
                    F.red.hp(r) = F.red.hp(r) - dmg;
                    if F.red.hp(r) <= 0
                        F.red.hp(r) = 0; F.red.alive(r) = false; hits = hits + 1;
                    end
                end
            end
            if rand() < 0.25, F.bunkers.intact(targetB) = false; end
            events{end+1} = sprintf('[%3.0fs] ARTY Salvo #%d on %s (Suppressed; %d Red KIA)', ...
                simTime, F.arty.salvosFired, T.bunkers.names{targetB}, hits); 
        end
    end

   
    % 2. RED SECTION DEFENSIVE FIRE (High-Ground + 360-deg Observation)
    
    aliveBlue = find(F.blue.alive);
    for r = 1:F.red.n
        if ~F.red.alive(r) || isempty(aliveBlue), continue; end

        % Find closest visible Blue soldier within 240m
        dists = hypot(F.blue.x(aliveBlue) - F.red.x(r), F.blue.y(aliveBlue) - F.red.y(r));
        [sortedD, ord] = sort(dists);
        tgt = [];
        for k = 1:min(5, numel(ord))
            if sortedD(k) > 240, break; end
            cand = aliveBlue(ord(k));
            if hasLOS(T, F.red.x(r), F.red.y(r), F.red.z(r), F.blue.x(cand), F.blue.y(cand), F.blue.z(cand))
                tgt = cand; tgtDist = sortedD(k); break;
            end
        end
        if isempty(tgt), continue; end

        % Stochastic hit probability per second
        pBase = 0.060;
        rangeFactor = max(0.20, 1 - tgtDist / 280);
        highGroundBonus = 1.25; % Hilltop defender advantage
        suppPenalty = 1.0;
        if F.red.suppressedTimer(r) > 0, suppPenalty = 0.35; end % Suppressed by Arty/Overwatch

        exposureBonus = 1.0;
        if strcmp(F.blue.status{tgt}, 'Breaching Wire'), exposureBonus = 1.45; end
        if F.blue.axisId(tgt) == 1, exposureBonus = 0.55; end % Overwatch uses ridge cover

        pHit = pBase * rangeFactor * highGroundBonus * suppPenalty * exposureBonus * dt;
        if rand() < pHit
            dmg = 35 + 35*rand();
            F.blue.hp(tgt) = F.blue.hp(tgt) - dmg;
            if F.blue.hp(tgt) <= 0
                F.blue.hp(tgt) = 0; F.blue.alive(tgt) = false;
                F.blue.status{tgt} = 'KIA (Red Fire)';
                events{end+1} = sprintf('[%3.0fs] BLUE #%d KIA by %s (%.0fm)', ...
                    simTime, tgt, T.bunkers.names{F.red.bunkerId(r)}, tgtDist); %#ok<AGROW>
                aliveBlue = find(F.blue.alive);
            end
        end
    end

    
    % 3. BLUE PLATOON OFFENSIVE FIRE (Fatigue-Scaled + Overwatch Suppression)
    
    aliveRed = find(F.red.alive);
    for i = 1:F.blue.n
        if ~F.blue.alive(i) || isempty(aliveRed), continue; end
        if strcmp(F.blue.status{i}, 'Breaching Wire') || strcmp(F.blue.status{i}, 'Reserve Holding')
            continue; % Cannot shoot effectively while cutting wire or holding rear
        end

        dists = hypot(F.red.x(aliveRed) - F.blue.x(i), F.red.y(aliveRed) - F.blue.y(i));
        [minD, idx] = min(dists);
        if minD > 220, continue; end
        tgtR = aliveRed(idx);

        if ~hasLOS(T, F.blue.x(i), F.blue.y(i), F.blue.z(i), F.red.x(tgtR), F.red.y(tgtR), F.red.z(tgtR))
            continue;
        end

        % Overwatch fire suppresses Red bunkers even without direct kills
        if F.blue.axisId(i) == 1 && rand() < 0.18 * dt
            F.red.suppressedTimer(tgtR) = max(F.red.suppressedTimer(tgtR), 4);
        end

        % Bunker cover protects Red until Blue closes within 30m (flank/grenade range)
        bId = F.red.bunkerId(tgtR);
        coverFactor = 0.22;
        if ~F.bunkers.intact(bId), coverFactor = 0.50; end
        if minD <= 45, coverFactor = 0.85; end

        fatigueFactor = 0.55 + 0.45 * F.blue.stamina(i);
        rangeFactor = max(0.20, 1 - minD / 250);
        pHit = 0.055 * rangeFactor * coverFactor * fatigueFactor * dt;

        if rand() < pHit
            dmg = 40 + 40*rand();
            F.red.hp(tgtR) = F.red.hp(tgtR) - dmg;
            if F.red.hp(tgtR) <= 0
                F.red.hp(tgtR) = 0; F.red.alive(tgtR) = false;
                events{end+1} = sprintf('[%3.0fs] RED defender in %s neutralized by BLUE #%d!', ...
                    simTime, T.bunkers.names{bId}, i); %#ok<AGROW>
                aliveRed = find(F.red.alive);
            end
        end
    end


  
    % 4. BUNKER CAPTURE & FIGHT-TO-ELIMINATION VICTORY CHECK
   
    for b = 1:4
        if ~F.bunkers.captured(b)
            redInB = (F.red.bunkerId == b) & F.red.alive;
            if ~any(redInB)
                F.bunkers.captured(b) = true;
                events{end+1} = sprintf('[%3.0fs] *** BUNKER %s CLEARED! ***', simTime, T.bunkers.names{b}); %#ok<AGROW>
            end
        end
    end

    blueAliveCount = sum(F.blue.alive);
    redAliveCount  = sum(F.red.alive);

    % Run until one team is completely eliminated
    if blueAliveCount == 0
        outcome = sprintf('RED WINS (Blue Eliminated | Red Left: %d/10)', redAliveCount);
    elseif redAliveCount == 0 || all(F.bunkers.captured)
        if blueAliveCount >= 18
            outcome = sprintf('BLUE WINS (Hilltop Secured | Blue Left: %d/30)', blueAliveCount);
        else
            outcome = sprintf('RED WINS — Pyrrhic Defeat (Blue Left: %d/30 < 60%%)', blueAliveCount);
        end
    end