SetFactory("OpenCASCADE");

// -------------------------
// PARAMETERS
// -------------------------
L   = 4*Pi;        // total length
R0  = Pi/3;        // since 2*pi = 6R  => R = pi/3
eps = 0.10;        // relative amplitude
Nw  = 6;           // number of waves along the pipe

// Cross-sections for lofting
secPerWave = 30;   // sections per wave
Nsec = Nw*secPerWave + 1;

Rmax = R0*(1 + eps);
tol  = 1e-5*R0;

// -------------------------
// CREATE SECTIONS
// -------------------------
For i In {0:Nsec-1}
  x = L*i/(Nsec-1);

  // sinusoidal radius with Nw waves over total length L
  r = R0*(1 - eps*Cos(2*Pi*Nw*x/L));

  Circle(1000+i) = {x, 0, 0, r};

  Rotate {{0,1,0}, {x,0,0}, Pi/2} {
    Curve{1000+i};
  }

  Curve Loop(2000+i) = {1000+i};
EndFor

// -------------------------
// LOFT VOLUME
// -------------------------
ThruSections(1) = {2000:2000+Nsec-1};

// -------------------------
// BOUNDARIES
// -------------------------
inlet() = Surface In BoundingBox{
  -tol, -Rmax-tol, -Rmax-tol,
   tol,  Rmax+tol,  Rmax+tol
};

outlet() = Surface In BoundingBox{
  L-tol, -Rmax-tol, -Rmax-tol,
  L+tol,  Rmax+tol,  Rmax+tol
};

allSurfaces() = Surface{:};
wall() = allSurfaces();
wall() -= {inlet()};
wall() -= {outlet()};

// -------------------------
// PHYSICAL GROUPS
// -------------------------
Physical Volume("fluid", 1) = {1};
Physical Surface("inlet", 11) = {inlet()};
Physical Surface("outlet", 12) = {outlet()};
Physical Surface("wall", 13) = {wall()};
