function [F, events] = updateMovement(T, F, dt, simTime)
% UPDATEMOVEMENT Advances all 30 Blue soldiers uphill over the real GeoTIFF, modeling slope slowdown, stamina/fatigue, minefield risk, and wire breaching.

    events = {};
    if ~isfield(F.obstacles, 'wireProgress')
        F.obstacles.wireProgress = zeros(4,1);
    end
    vBase = 2.4; % Base tactical jog speed (m/s) on flat ground

    % Check how many bunkers are already captured
    numCaptured = sum(F.bunkers.captured);

    % Auto-commit Overwatch if all assault/flanking/reserve units are KIA
    if any(F.blue.alive & F.blue.holdDist > 0) && ~any(F.blue.alive & F.blue.holdDist == 0)
        F.blue.holdDist(F.blue.alive) = 0;
        events{end+1} = sprintf('[%3.0fs] OVERWATCH committed to assault (assault elements depleted)!', simTime);
    end

    for i = 1:F.blue.n
        if ~F.blue.alive(i)
            F.blue.status{i} = 'KIA';
            continue;
        end

        ax = F.blue.axisId(i);

        % 1. Re-task to nearest active bunker if assigned bunker is captured
        tb = F.blue.targetBunker(i);
        if F.bunkers.captured(tb)
            activeB = find(~F.bunkers.captured);
            if isempty(activeB)
                F.blue.status{i} = 'Objective Secured';
                continue;
            end
            dists = hypot(T.bunkers.x(activeB) - F.blue.x(i), ...
                          T.bunkers.y(activeB) - F.blue.y(i));
            [~, bestIdx] = min(dists);
            tb = activeB(bestIdx);
            F.blue.targetBunker(i) = tb;
        end

        % Vector toward target bunker
        dx = T.bunkers.x(tb) - F.blue.x(i);
        dy = T.bunkers.y(tb) - F.blue.y(i);
        distToBunker = hypot(dx, dy);
        distToPeak   = hypot(F.blue.x(i), F.blue.y(i));

        % 2. Reserve holds until t >= 40s or any wire is breached
        if ax == 4 && simTime < 40 && ~any(F.obstacles.wireBreached)
            F.blue.status{i} = 'Reserve Holding';
            continue;
        end

        % 3. Overwatch Base holds ONLY while < 2 bunkers cleared AND it has LOS to a living Red defender
        if F.blue.holdDist(i) > 0 && distToPeak <= F.blue.holdDist(i) && numCaptured < 2
            hasTargetLOS = false;
            aliveRedIdx = find(F.red.alive);
            for r = aliveRedIdx'
                if hasLOS(T, F.blue.x(i), F.blue.y(i), F.blue.z(i), ...
                             F.red.x(r),  F.red.y(r),  F.red.z(r))
                    hasTargetLOS = true;
                    break;
                end
            end
            if hasTargetLOS
                F.blue.status{i} = 'Overwatch Firing';
                F.blue.stamina(i) = min(1.0, F.blue.stamina(i) + 0.004 * dt);
                continue;
            end
        end

        % Already in close-quarters assault range of target bunker
        if distToBunker <= 10
            F.blue.status{i} = 'Assaulting Bunker';
            continue;
        end

        % 4. Minefield Belt Check (between mineInnerR and mineOuterR)
        inMines = (distToPeak <= T.mineOuterR) && (distToPeak >= T.mineInnerR);
        mineSpeedFactor = 1.0;
        if inMines && ~F.blue.mineChecked(i)
            F.blue.mineChecked(i) = true;
            if F.obstacles.mineLaneCleared(ax)
                pMine = 0.02; % Safe cleared lane (minimal residual risk)
            elseif F.blue.isBreacher(i)
                pMine = 0.06; % Breacher carefully probes & clears lane
                F.obstacles.mineLaneCleared(ax) = true;
                events{end+1} = sprintf('[%3.0fs] Breacher cleared mine lane on Axis %d', simTime, ax); %#ok<AGROW>
            else
                pMine = 0.22; % Unbreached minefield -> heavy casualty risk
            end
            if rand() < pMine
                F.blue.hp(i) = F.blue.hp(i) - (80 + 25*rand());
                if F.blue.hp(i) <= 0
                    F.blue.hp(i) = 0; F.blue.alive(i) = false;
                    F.blue.status{i} = 'KIA (Mine)';
                    events{end+1} = sprintf('[%3.0fs] BLUE #%d KIA in minefield (Axis %d)!', simTime, i, ax); %#ok<AGROW>
                    continue;
                else
                    F.blue.stamina(i) = max(0.30, F.blue.stamina(i) - 0.35);
                    events{end+1} = sprintf('[%3.0fs] BLUE #%d wounded by mine!', simTime, i); %#ok<AGROW>
                end
            end
        end
        if inMines && ~F.obstacles.mineLaneCleared(ax)
            mineSpeedFactor = 0.45;
        end

        % 5. Barbed-Wire Perimeter Breaching
        atWire = (distToPeak <= T.wireRadius + 4) && (distToPeak >= T.wireRadius - 6);
        if atWire && ~F.obstacles.wireBreached(ax)
            F.blue.status{i} = 'Breaching Wire';
            breachRate = 1/24; % Regular infantry: 24s
            if F.blue.isBreacher(i), breachRate = 1/10; end % Breacher: 10s
            F.obstacles.wireProgress(ax) = F.obstacles.wireProgress(ax) + breachRate * dt;
            if F.obstacles.wireProgress(ax) >= 1.0
                F.obstacles.wireBreached(ax) = true;
                events{end+1} = sprintf('[%3.0fs] Barbed wire BREACHED on Axis %d!', simTime, ax); %#ok<AGROW>
            end
            continue; % Halted while cutting wire
        end

        % 6. Steering Direction: Standard vs. GWO Encirclement vs. DSO Adaptive Squadron
        ux = dx / distToBunker;
        uy = dy / distToBunker;

        if strcmp(F.scenario, 'gwo')
            % GWO Wolf-Pack Encirclement (Alpha, Beta, Delta Guidance)
            % Parameter 'a' decreases linearly from 2 -> 0 (encircle -> attack)
            a = max(0, 2 * (1 - simTime / 240));
            aliveIdx = find(F.blue.alive);
            % Fitness = closer to target bunker + higher stamina
            bDists = hypot(T.bunkers.x(tb) - F.blue.x(aliveIdx), T.bunkers.y(tb) - F.blue.y(aliveIdx));
            [~, rankOrd] = sort(bDists - 25 * F.blue.stamina(aliveIdx));
            topK = aliveIdx(rankOrd(1:min(3, numel(rankOrd)))); % Alpha, Beta, Delta

            % Combine target bunker pull with GWO encirclement around top-3 leaders
            lx = mean(F.blue.x(topK)); ly = mean(F.blue.y(topK));
            A = 2*a*rand() - a;  C = 2*rand();
            % Tangential flank offset during exploration phase (high 'a')
            tx = -uy; ty = ux;
            flankSign = 1; if mod(i,2)==0, flankSign = -1; end
            gx = (T.bunkers.x(tb) + 0.25*(lx - F.blue.x(i))) - 0.15*A*abs(C*T.bunkers.x(tb) - F.blue.x(i)) + flankSign*18*a*tx;
            gy = (T.bunkers.y(tb) + 0.25*(ly - F.blue.y(i))) - 0.15*A*abs(C*T.bunkers.y(tb) - F.blue.y(i)) + flankSign*18*a*ty;
            gNorm = max(1e-6, hypot(gx - F.blue.x(i), gy - F.blue.y(i)));
            ux = (gx - F.blue.x(i)) / gNorm;
            uy = (gy - F.blue.y(i)) / gNorm;

        elseif strcmp(F.scenario, 'dso')
            % DSO Self-Adaptive Squadron (Leader + Neighbor Cohesion + Slope/LOS Avoidance)
            % Probe 5 candidate headings (-60, -30, 0, +30, +60 deg) to avoid steep cliffs
            baseAng = atan2(uy, ux);
            candOffsets = deg2rad([-60, -30, 0, 30, 60]);
            bestScore = -inf; bestAng = baseAng;
            zCur = T.getZ(F.blue.x(i), F.blue.y(i));
            for c = 1:numel(candOffsets)
                angC = baseAng + candOffsets(c);
                px = F.blue.x(i) + 12*cos(angC); py = F.blue.y(i) + 12*sin(angC);
                slpC = max(0, (T.getZ(px, py) - zCur) / 12);
                progC = distToBunker - hypot(T.bunkers.x(tb)-px, T.bunkers.y(tb)-py);
                % Distance-weighted neighbor cohesion W_ij = 1 / (||Xj - Xi|| + eps)
                sameAx = find(F.blue.alive & F.blue.axisId == ax);
                if numel(sameAx) > 1
                    nd = hypot(F.blue.x(sameAx)-px, F.blue.y(sameAx)-py);
                    cohesion = mean(1 ./ (nd + 15));
                else
                    cohesion = 0;
                end
                score = progC - 14*slpC + 10*cohesion;
                if score > bestScore, bestScore = score; bestAng = angC; end
            end
            ux = cos(bestAng);
            uy = sin(bestAng);
        end

        % Directional Uphill Slope & Stamina Physics
        zNow  = T.getZ(F.blue.x(i), F.blue.y(i));
        zNext = T.getZ(F.blue.x(i) + ux*4, F.blue.y(i) + uy*4);
        dirSlope = (zNext - zNow) / 4;

        slopePenalty = exp(-2.8 * max(0, dirSlope));
        staminaFactor = 0.45 + 0.55 * F.blue.stamina(i);
        speed = vBase * slopePenalty * staminaFactor * mineSpeedFactor;

        F.blue.x(i) = F.blue.x(i) + ux * speed * dt;
        F.blue.y(i) = F.blue.y(i) + uy * speed * dt;
        F.blue.z(i) = T.getZ(F.blue.x(i), F.blue.y(i)) + 2.0;

        drain = (0.0022 + 0.0085 * max(0, dirSlope)) * dt;
        F.blue.stamina(i) = max(0.30, F.blue.stamina(i) - drain);
        F.blue.status{i} = sprintf('Climbing (%s)', upper(F.scenario));
    end
end