function visible = hasLOS(T, x1, y1, z1, x2, y2, z2)
% HASLOS Checks 3D terrain Line-of-Sight between two points using 15 ray samples.
    t = linspace(0.08, 0.92, 15);
    xs = x1 + t .* (x2 - x1);
    ys = y1 + t .* (y2 - y1);
    zsRay = (z1 + 1.5) + t .* ((z2 + 1.5) - (z1 + 1.5)); % Eye-height sightline
    zsTerr = T.getZ(xs, ys);
    visible = all(zsRay > zsTerr);
end