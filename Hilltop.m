function Hilltop()
% Interactive 3D GIS Hilltop Assault Wargame Simulation

    T = loadGeoTerrain('Imported_GeoTIFF.mat', 600);

    state.T = T;
    state.F = [];
    state.simTime = 0;
    state.running = false;
    state.outcome = 'READY';
    state.histT = 0; state.histB = 30; state.histR = 10;

    fig = uifigure('Name', 'WARDEC 3D Hilltop Assault Simulation (Real GIS DEM)', ...
        'Position', [45 35 1340 770], 'Color', [0.10 0.12 0.15]);

    gl = uigridlayout(fig, [1 2]);
    gl.ColumnWidth = {'2.35x', '1x'};
    gl.Padding = [10 10 10 10];
    gl.BackgroundColor = [0.10 0.12 0.15];

    % Left: 3D GIS Battlefield Axes
    ax3 = uiaxes(gl);
    ax3.BackgroundColor = [0.08 0.09 0.12];
    ax3.XColor = [0.85 0.88 0.92]; ax3.YColor = [0.85 0.88 0.92]; ax3.ZColor = [0.85 0.88 0.92];
    ax3.GridColor = [0.35 0.38 0.42];
    ax3.Title.Color = [0.95 0.97 1.0];
    ax3.XLabel.String = 'East-West (m)';
    ax3.YLabel.String = 'North-South (m)';
    ax3.ZLabel.String = 'Elevation (m ASL)';

    % Right: Control & Analytics Panel
    rp = uigridlayout(gl, [9 1]);
    rp.RowHeight = {40, 142, 40, 60, 70, 150, 20, '1x', 22};
    rp.Padding = [8 6 8 6];
    rp.RowSpacing = 5;
    rp.BackgroundColor = [0.14 0.16 0.20];

    lblBanner = uilabel(rp, 'Text', 'READY — Select Scenario & Press Start', ...
        'FontWeight', 'bold', 'FontSize', 12.5, 'HorizontalAlignment', 'center', ...
        'BackgroundColor', [0.18 0.24 0.34], 'FontColor', [1 1 1]);

    % Controls Grid (5 rows)
    ctrlGrid = uigridlayout(rp, [5 2]);
    ctrlGrid.ColumnWidth = {'1x', '1.45x'};
    ctrlGrid.RowHeight = {24, 24, 24, 24, 24};
    ctrlGrid.Padding = [2 2 2 2]; ctrlGrid.RowSpacing = 4;
    ctrlGrid.BackgroundColor = [0.14 0.16 0.20];

    uilabel(ctrlGrid, 'Text', 'Scenario:', 'FontColor', [0.9 0.9 0.9], 'FontWeight', 'bold');
    ddScen = uidropdown(ctrlGrid, ...
        'Items', {'DSO Adaptive Squadron + Arty', ...
                  'GWO Wolf-Pack Encirclement + Arty', ...
                  'Coordinated Multi-Axis + Arty', ...
                  'Coordinated Multi-Axis (No Arty)', ...
                  'Frontal Single-Axis + Arty', ...
                  'Frontal Single-Axis (No Arty)', ...
                  'Randomized 360° Blue Placement'}, ...
        'ItemsData', {'dso', 'gwo', 'coordinated_arty', 'coordinated_noarty', ...
                      'frontal_arty', 'frontal_noarty', 'random'}, ...
        'Value', 'dso');

    uilabel(ctrlGrid, 'Text', 'Attack Direction:', 'FontColor', [0.9 0.9 0.9], 'FontWeight', 'bold');
    ddDir = uidropdown(ctrlGrid, ...
        'Items', {'North-West (135°)', 'North (90°)', 'North-East (45°)', 'East (0°)', ...
                  'South-East (315°)', 'South (270°)', 'South-West (225°)', 'West (180°)'}, ...
        'ItemsData', [135, 90, 45, 0, 315, 270, 225, 180], 'Value', 135);

    uilabel(ctrlGrid, 'Text', 'Arty Salvos:', 'FontColor', [0.9 0.9 0.9]);
    spArty = uispinner(ctrlGrid, 'Limits', [0 30], 'Value', 15);

    uilabel(ctrlGrid, 'Text', 'Random Seed:', 'FontColor', [0.9 0.9 0.9]);
    spSeed = uispinner(ctrlGrid, 'Limits', [1 999], 'Value', 42);

    uilabel(ctrlGrid, 'Text', 'Sim Speed:', 'FontColor', [0.9 0.9 0.9]);
    ddSpeed = uidropdown(ctrlGrid, 'Items', {'1x (Real-Time)','2x','4x','8x'}, ...
        'ItemsData', [1 2 4 8], 'Value', 4);

    % Action Buttons
    btnGrid = uigridlayout(rp, [1 3]);
    btnGrid.Padding = [0 2 0 2]; btnGrid.BackgroundColor = [0.14 0.16 0.20];
    btnStart = uibutton(btnGrid, 'Text', 'Start / Resume', 'FontWeight', 'bold', ...
        'BackgroundColor', [0.15 0.55 0.30], 'FontColor', [1 1 1]);
    btnPause = uibutton(btnGrid, 'Text', 'Pause', 'FontWeight', 'bold', ...
        'BackgroundColor', [0.75 0.50 0.10], 'FontColor', [1 1 1]);
    btnReset = uibutton(btnGrid, 'Text', 'Reset', 'FontWeight', 'bold', ...
        'BackgroundColor', [0.55 0.20 0.20], 'FontColor', [1 1 1]);

    % Force Counters
    lblStats = uilabel(rp, 'Text', '', 'FontColor', [0.92 0.95 1.0], ...
        'FontSize', 11, 'WordWrap', 'on', 'BackgroundColor', [0.11 0.13 0.17]);

    % Unit Inspector
    inspGrid = uigridlayout(rp, [2 2]);
    inspGrid.ColumnWidth = {'1x', '1.3x'}; inspGrid.RowHeight = {22, 40};
    inspGrid.Padding = [2 2 2 2]; inspGrid.BackgroundColor = [0.14 0.16 0.20];
    uilabel(inspGrid, 'Text', 'Inspect Blue Unit:', 'FontColor', [0.85 0.9 1.0], 'FontWeight', 'bold');
    ddUnit = uidropdown(inspGrid, 'Items', arrayfun(@(k) sprintf('Blue #%d',k), 1:30, 'UniformOutput', false), ...
        'ItemsData', 1:30, 'Value', 9);
    lblUnit = uilabel(inspGrid, 'Text', '', 'FontColor', [0.85 0.95 0.90], 'FontSize', 10, 'WordWrap', 'on');
    lblUnit.Layout.Column = [1 2];

    % Live Attrition Plot (Dynamic X-Axis matching actual mission time)
    axAtt = uiaxes(rp);
    axAtt.BackgroundColor = [0.10 0.12 0.15];
    axAtt.XColor = [0.8 0.8 0.8]; axAtt.YColor = [0.8 0.8 0.8];
    axAtt.Title.String = 'Force Strength Over Mission Time'; axAtt.Title.Color = [0.9 0.9 0.9];
    axAtt.XLabel.String = 'Mission Time (s)'; axAtt.YLabel.String = 'Alive';
    ylim(axAtt, [0 32]); xlim(axAtt, [0 60]); grid(axAtt, 'on'); hold(axAtt, 'on');
    yline(axAtt, 18, '--', 'Color', [0.95 0.75 0.20], 'LineWidth', 1.2, 'Label', 'Blue 60% Min (18)');
    hLineB = plot(axAtt, 0, 30, '-', 'Color', [0.2 0.65 1.0], 'LineWidth', 2);
    hLineR = plot(axAtt, 0, 10, '-', 'Color', [1.0 0.25 0.25], 'LineWidth', 2);

    % Tactical Event Log
    uilabel(rp, 'Text', 'Tactical Event & Adjudication Log:', 'FontColor', [0.9 0.9 0.9], 'FontWeight', 'bold');
    txtLog = uitextarea(rp, 'Editable', 'off', 'BackgroundColor', [0.09 0.10 0.13], ...
        'FontColor', [0.82 0.92 0.85], 'FontName', 'Consolas', 'FontSize', 9.5);

    uilabel(rp, 'Text', sprintf('GIS DEM: %s | Peak: %.1fm ASL', T.geoInfo, T.maxElev), ...
        'FontColor', [0.65 0.70 0.78], 'FontSize', 9.5, 'HorizontalAlignment', 'center');

    % Static 3D Terrain (hidden from legend so no data1/data2)
    surf(ax3, T.X, T.Y, T.Z, 'EdgeColor', 'none', 'FaceAlpha', 0.92, 'HandleVisibility', 'off'); hold(ax3, 'on');
    colormap(ax3, turbo);
    contour3(ax3, T.X, T.Y, T.Z, 14, 'k-', 'LineWidth', 0.5, 'HandleVisibility', 'off');

    ang = linspace(0, 2*pi, 140);
    plot3(ax3, T.wireRadius*cos(ang), T.wireRadius*sin(ang), T.getZ(T.wireRadius*cos(ang), T.wireRadius*sin(ang))+2, ...
        'm--', 'LineWidth', 1.8, 'DisplayName', 'Barbed Wire');
    plot3(ax3, T.mineOuterR*cos(ang), T.mineOuterR*sin(ang), T.getZ(T.mineOuterR*cos(ang), T.mineOuterR*sin(ang))+1.5, ...
        'y:', 'LineWidth', 1.6, 'DisplayName', 'Minefield Belt');

    hBunkersActive  = scatter3(ax3, T.bunkers.x, T.bunkers.y, T.bunkers.z, 170, [0.95 0.15 0.15], 's', 'filled', 'MarkerEdgeColor', 'w', 'DisplayName', 'Active Red Bunkers');
    hBunkersCleared = scatter3(ax3, nan, nan, nan, 170, [0.15 0.80 0.35], 's', 'filled', 'MarkerEdgeColor', 'w', 'DisplayName', 'Cleared Bunkers');
    hRed      = scatter3(ax3, nan, nan, nan, 45, [1 0.25 0.25], 'o', 'filled', 'DisplayName', 'Red Section (10)');
    hBlue     = scatter3(ax3, nan, nan, nan, 65, [0.15 0.55 1.0], '^', 'filled', 'MarkerEdgeColor', 'w', 'DisplayName', 'Blue Platoon (30)');
    hBlueKIA  = scatter3(ax3, nan, nan, nan, 45, [0.55 0.55 0.55], 'x', 'LineWidth', 1.5, 'DisplayName', 'Blue KIA');
    hArtyOrig = scatter3(ax3, nan, nan, nan, 140, [1.0 0.55 0.0], 'd', 'filled', 'MarkerEdgeColor', 'w', 'DisplayName', 'Rear Arty Battery');
    hArtyArc  = plot3(ax3, nan, nan, nan, '-', 'Color', [1.0 0.70 0.10], 'LineWidth', 2.4, 'DisplayName', 'Arty Trajectory');
    hArtyImp  = scatter3(ax3, nan, nan, nan, 240, [1.0 0.45 0.0], 'p', 'filled', 'MarkerEdgeColor', 'y', 'HandleVisibility', 'off');

    lgd = legend(ax3, 'Location', 'northeast', 'TextColor', [0.92 0.95 1.0], 'Color', [0.12 0.14 0.18]);
    lgd.FontSize = 8.5;
    view(ax3, 40, 34); grid(ax3, 'on'); axis(ax3, 'tight');

    % Callbacks
    ddScen.ValueChangedFcn   = @(~,~) onScenarioChange();
    ddDir.ValueChangedFcn    = @(~,~) resetSim();
    spSeed.ValueChangedFcn   = @(~,~) resetSim();
    spArty.ValueChangedFcn   = @(~,~) resetSim();
    btnReset.ButtonPushedFcn = @(~,~) resetSim();
    btnPause.ButtonPushedFcn = @(~,~) pauseSim();
    btnStart.ButtonPushedFcn = @(~,~) startSim();
    ddUnit.ValueChangedFcn   = @(~,~) updateUnitTelemetry();
    fig.CloseRequestFcn      = @(~,~) closeApp();

    resetSim();

    function onScenarioChange()
        if contains(ddScen.Value, 'noarty')
            spArty.Value = 0;
        elseif strcmp(ddScen.Value, 'random')
            spArty.Value = 10;
        else
            spArty.Value = 15;
        end
        if startsWith(ddScen.Value, 'frontal')
            ddDir.Value = 270; % Default South for frontal
        end
        resetSim();
    end

    function resetSim()
        state.running = false;
        rng(spSeed.Value);
        state.F = initForces(state.T, ddScen.Value, spArty.Value, ddDir.Value);
        state.simTime = 0;
        state.outcome = 'READY';
        state.histT = 0; state.histB = 30; state.histR = 10;
        state.artyArcX = []; state.artyArcY = []; state.artyArcZ = [];
        state.artyImpX = []; state.artyImpY = []; state.artyImpZ = [];
        state.artyTimer = 0;
        txtLog.Value = {sprintf('--- %s | Dir: %d deg | Arty: %d | Seed: %d ---', ...
            upper(ddScen.Value), ddDir.Value, spArty.Value, spSeed.Value)};
        lblBanner.Text = 'READY — Press Start / Resume to Begin';
        lblBanner.BackgroundColor = [0.18 0.24 0.34];
        set(hArtyOrig, 'XData', state.F.arty.originX, 'YData', state.F.arty.originY, 'ZData', state.F.arty.originZ+4);
        set(hArtyArc, 'XData', nan, 'YData', nan, 'ZData', nan);
        set(hArtyImp, 'XData', nan, 'YData', nan, 'ZData', nan);
        xlim(axAtt, [0 60]);
        refreshVisuals();
    end

    function pauseSim()
        state.running = false;
        if strcmp(state.outcome, 'ONGOING')
            lblBanner.Text = sprintf('PAUSED at t = %ds', state.simTime);
            lblBanner.BackgroundColor = [0.55 0.40 0.10];
        end
    end

    function startSim()
        if ~strcmp(state.outcome, 'READY') && ~strcmp(state.outcome, 'ONGOING')
            resetSim();
        end
        state.running = true;
        state.outcome = 'ONGOING';
        lblBanner.Text = 'SIMULATION RUNNING...';
        lblBanner.BackgroundColor = [0.14 0.42 0.26];

       dt = 1.0;
        while state.running && isvalid(fig) && strcmp(state.outcome, 'ONGOING')
            state.simTime = state.simTime + dt;
            [state.F, ev1] = updateMovement(state.T, state.F, dt, state.simTime);
            [state.F, ev2, state.outcome] = stepCombat(state.T, state.F, dt, state.simTime);

            % 3-second artillery trajectory pulse
            if ~isempty(state.F.arty.lastArc)
                state.artyArcX = state.F.arty.lastArc(:,1);
                state.artyArcY = state.F.arty.lastArc(:,2);
                state.artyArcZ = state.F.arty.lastArc(:,3);
                state.artyImpX = state.F.arty.impactPos(1);
                state.artyImpY = state.F.arty.impactPos(2);
                state.artyImpZ = state.F.arty.impactPos(3) + 4;
                state.artyTimer = 3;
            elseif state.artyTimer > 0
                state.artyTimer = state.artyTimer - dt;
            end

            % Update Tactical Event & Adjudication Log
            allEv = [ev1(:); ev2(:)];
            if ~isempty(allEv)
                curLog = txtLog.Value;
                txtLog.Value = [allEv; curLog(1:min(end, 100))];
            end

            state.histT(end+1) = state.simTime;
            state.histB(end+1) = sum(state.F.blue.alive);
            state.histR(end+1) = sum(state.F.red.alive);

            refreshVisuals();
            drawnow limitrate;
            pause(max(0.01, 0.16 / ddSpeed.Value));
        end

        if isvalid(fig) && ~strcmp(state.outcome, 'ONGOING') && ~strcmp(state.outcome, 'READY')
            state.running = false;
            lblBanner.Text = state.outcome;
            if startsWith(state.outcome, 'BLUE')
                lblBanner.BackgroundColor = [0.10 0.42 0.78];
            else
                lblBanner.BackgroundColor = [0.75 0.15 0.15];
            end
            txtLog.Value = [{sprintf('=== FINAL VERDICT (%ds): %s ===', state.simTime, state.outcome)}; txtLog.Value];
            refreshVisuals();
        end
    end

    function refreshVisuals()
        F = state.F; T = state.T;
        bAlive = F.blue.alive; rAlive = F.red.alive;
        cap = F.bunkers.captured;

        set(hBlue, 'XData', F.blue.x(bAlive), 'YData', F.blue.y(bAlive), 'ZData', F.blue.z(bAlive)+2);
        set(hBlueKIA, 'XData', F.blue.x(~bAlive), 'YData', F.blue.y(~bAlive), 'ZData', F.blue.z(~bAlive)+2);
        set(hRed,  'XData', F.red.x(rAlive),  'YData', F.red.y(rAlive),  'ZData', F.red.z(rAlive)+2);
        set(hBunkersActive,  'XData', T.bunkers.x(~cap), 'YData', T.bunkers.y(~cap), 'ZData', T.bunkers.z(~cap));
        set(hBunkersCleared, 'XData', T.bunkers.x(cap),  'YData', T.bunkers.y(cap),  'ZData', T.bunkers.z(cap));

        if state.artyTimer > 0 && ~isempty(state.artyArcX)
            set(hArtyArc, 'XData', state.artyArcX, 'YData', state.artyArcY, 'ZData', state.artyArcZ);
            set(hArtyImp, 'XData', state.artyImpX, 'YData', state.artyImpY, 'ZData', state.artyImpZ);
        else
            set(hArtyArc, 'XData', nan, 'YData', nan, 'ZData', nan);
            set(hArtyImp, 'XData', nan, 'YData', nan, 'ZData', nan);
        end

        avgStam = 0;
        if any(bAlive), avgStam = 100 * mean(F.blue.stamina(bAlive)); end
        ax3.Title.String = sprintf('Mission Time: %ds | Blue: %d/30 | Red: %d/10 | Bunkers: %d/4 | Avg Stamina: %.0f%%', ...
            state.simTime, sum(bAlive), sum(rAlive), sum(cap), avgStam);

        lblStats.Text = sprintf('Mission Time: %ds   |   Arty Fired: %d / %d\nBlue Alive: %d / 30 (Min 18)   |   Red Alive: %d / 10\nBunkers Cleared: %d / 4   |   Avg Stamina: %.0f%%', ...
            state.simTime, F.arty.salvosFired, F.arty.totalSalvos, sum(bAlive), sum(rAlive), sum(cap), avgStam);

        set(hLineB, 'XData', state.histT, 'YData', state.histB);
        set(hLineR, 'XData', state.histT, 'YData', state.histR);
        xlim(axAtt, [0, max(60, state.simTime + 10)]);
        updateUnitTelemetry();
    end

    function updateUnitTelemetry()
        if isempty(state.F), return; end
        u = ddUnit.Value;
        F = state.F;
        slp = atand(state.T.getSlope(F.blue.x(u), F.blue.y(u)));
        lblUnit.Text = sprintf('Role: %s | Status: %s\nHP: %.0f/100 | Stamina: %.0f%% | Local Slope: %.1f deg', ...
            F.blue.role{u}, F.blue.status{u}, F.blue.hp(u), 100*F.blue.stamina(u), slp);
    end

    function closeApp()
        state.running = false;
        delete(fig);
    end
end