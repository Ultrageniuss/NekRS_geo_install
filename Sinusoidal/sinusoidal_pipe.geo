SetFactory("OpenCASCADE");

// -------------------------
// PARAMETERS
// -------------------------
R0 = Pi/3;  // reference radius
Re = 2500;
wavelengthOverR = 4;
Nw = 3.5;   // Three full periods and a half period for reflection symmetry.
DefineConstant[
  beta = {0.5, Min -0.99, Max 0.99, Step 0.01, Name "Geometry/beta"}
];

L     = Nw*wavelengthOverR*R0;
WoEff = Sqrt(Pi*Re/wavelengthOverR);

// Cross-sections for lofting
intervalsPerWave = 30;
Nsec = Ceil(Nw*intervalsPerWave) + 1;

Rmax = R0/Sqrt(1 - Abs(beta));
tol  = 1e-5*R0;

// -------------------------
// CREATE SECTIONS
// -------------------------
For i In {0:Nsec-1}
  x = L*i/(Nsec-1);

  k = 2*WoEff^2*x/(Re*R0);  // dimensionless phase at x
  r = R0/Sqrt(1 + beta*Sin(k));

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
