"""Ember beetles. All three are built facing +Z. The horns point up."""
from math import sqrt

INK = '20172e'
IRON = '3c3151'
STEEL = '716283'
RED = 'f62822'
WINE = '8e1730'
ORANGE = 'ff6414'
YOLK = 'ffb31a'
GOLD = 'ffc334'
LIGHT = 'fffa7c'
WHITE = 'fff6d7'
SIDES = (-1, 1)


def _mirror(m, side, verts, faces, color, finish=1):
    m.mesh([(side*x,y,z) for x,y,z in verts],
           [face if side>0 else face[::-1] for face in faces], color, finish)


def _horn(m, side, rows, colors):
    """Ridged horns with a diamond profile, swept through a series of sections."""
    levels = []
    for x,y,z,w,d in rows:
        levels.append([(x+u*w,y,z+v*d) for u,v in
                       [(-1,0),(-.66,.69),(-.16,1),(.69,.66),(1,0),(0,-1)]])
    for a,b,c in zip(levels,levels[1:],colors):
        _mirror(m, side, a+b, [(j,(j+1)%6,(j+1)%6+6,j+6) for j in range(6)], *c)
    _mirror(m,side,levels[0],[tuple(range(5,-1,-1))], *colors[0])
    _mirror(m,side,levels[-1],[tuple(range(6))], *colors[-1])


def _shell(m, side, outline, peak, col, rim, depth=.11, finish=1):
    # Sculpted shell panels. The outer corners can recede into the rounded hull.
    if sum(outline[j-1][0]*p[1] - outline[j-1][1]*p[0] for j,p in enumerate(outline)) < 0:
        outline = outline[::-1]
    n = len(outline)
    _mirror(m,side,outline+[peak], [((j-1)%n,j,n) for j in range(n)],col,finish)
    back = [(x,y,z-depth) for x,y,z in outline]
    _mirror(m,side,outline+back, [((j-1)%n,(j-1)%n+n,j+n,j) for j in range(n)]
            + [tuple(range(2*n-1,n-1,-1))],rim)


def _face(m, origin, size, level):
    x,y,z = origin
    rx,ry,rz = size
    m.ell(origin,size,'1d1026',2,n=14 if level==1 else 18,k=8)

    def lens(side, shape, col, lift, glow=8):
        # Project beveled lenses onto the curving face, separated from the visor.
        def point(u,v):
            return (u*rx,y+v*ry,z+rz*sqrt(max(.01,1-u*u-v*v))+lift)
        center=(sum(p[0] for p in shape)/len(shape),sum(p[1] for p in shape)/len(shape))
        px,py,pz = point(*center)
        _shell(m,side,[point(u,v) for u,v in shape],(px,py,pz+.006),col,'c63520',.08,glow)

    for s in SIDES:
        if level == 1:
            lens(s,[(.12,.17),(.66,.51),(.79,.40),(.75,-.12),(.50,-.34),(.23,-.24)],LIGHT,.036)
            lens(s,[(.34,.21),(.48,.30),(.53,.06),(.43,-.19),(.34,-.09)],'e4320e',.061)
            lens(s,[(.37,.13),(.46,.26),(.51,.16),(.42,.03)],'ffffff',.076)
        elif level == 2:
            lens(s,[(.085,.13),(.84,.53),(.77,-.05),(.48,-.41),(.18,-.28)],'ff5b10',.037)
            lens(s,[(.12,.13),(.78,.48),(.66,-.04),(.46,-.25),(.20,-.22)],LIGHT,.065)
            lens(s,[(.34,.21),(.48,.30),(.54,.08),(.43,-.18),(.35,-.06)],'ff5210',.09)
        else:
            lens(s,[(.08,.14),(.85,.50),(.81,-.04),(.46,-.43),(.15,-.31)],'ff3519',.04)
            lens(s,[(.14,.135),(.78,.44),(.67,-.04),(.40,-.29),(.22,-.21)],YOLK,.063)
            lens(s,[(.28,.16),(.55,.33),(.49,.0),(.37,-.19),(.29,-.1)],'fffdd4',.092)


def _leg(m,s,root,knee,ankle,toe,w):
    def p(xyz):
        return (s*xyz[0], *xyz[1:])
    m.tube([p(root),p(knee),p(ankle)],[w*1.15,w*.94,w*.53],STEEL,7,n=6)
    m.ell(p(knee),w*1.11,IRON,7,n=7,k=4)
    bend = [(u*.73+v*.27) for u,v in zip(knee,ankle)]
    m.tube([p(knee),p(bend),p(ankle),p(toe)],[w*.82,w*1.19,w,0],ORANGE,n=6)


def _ram(m):
    m.ell((0,-.093,-.036),(.69,.625,.517),ORANGE,n=14,k=8)
    _face(m,(0,-.12,.299),(.591,.368,.225),1)
    for s in SIDES:
        _leg(m,s,(.45,.00,.00),(.77,.135,.018),(.85,-.016,.10),(.85,-.195,.19),.126)
        _leg(m,s,(.31,-.37,-.07),(.56,-.44,.012),(.64,-.59,.12),(.60,-.778,.186),.121)
        # Cheeks and the pair of small, out-pointing fangs.
        m.ell((.351*s,-.403,.286),(.20,.114,.143),RED,n=8,k=4,rot=s*27)
        m.tube([(.182*s,-.376,.431),(.151*s,-.481,.495),(.074*s,-.557,.522)],
               [.087,.062,0],WHITE,n=6)
        _shell(m,s,[(.026,.058,.512),(.18,.203,.452),(.39,.283,.248),
                    (.527,.16,.245),(.46,.092,.405)],(.255,.156,.496),YOLK,WINE,.123)
    _horn(m,1,[(0,.063,.495,.097,.07),(0,.257,.423,.217,.154),
               (0,.32,.416,.219,.163),(0,.446,.396,.191,.151),
               (0,.714,.447,.125,.118),(0,1.01,.687,0,0)],
          [(WINE,), (IRON,7), (YOLK,7), (ORANGE,), (GOLD,)])


def _guard(m):
    m.ell((0,-.047,-.115),(.65,.637,.534),WINE,n=14,k=8)
    m.ell((0,.135,.056),(.612,.468,.457),ORANGE,n=12,k=6)
    _face(m,(0,-.002,.341),(.526,.343,.225),2)
    _horn(m,1,[(0,-.917,.11,0,0),(0,-.647,.11,.26,.15),
               (0,-.47,.088,.337,.237),(0,-.25,.066,.33,.243)],[(GOLD,7),(RED,),(IRON,7)])
    for s in SIDES:
        _leg(m,s,(.26,-.322,-.09),(.575,-.46,-.095),(.554,-.616,.102),(.404,-.808,.255),.104)
        _horn(m,s,[(.281,.114,.34,.123,.108),(.31,.289,.346,.178,.16),
                   (.385,.401,.339,.161,.156),(.468,.569,.368,.147,.132),
                   (.462,.749,.445,.097,.101),(.296,1.014,.616,0,0)],
              [(IRON,7),(GOLD,7),(RED,),(ORANGE,),(GOLD,)])
        _shell(m,s,[(.175,-.28,.43),(.45,-.118,.407),(.54,-.22,.327),(.373,-.474,.30),
                    (.187,-.533,.337)],(.345,-.294,.526),ORANGE,WINE,.21)
        m.tube([(.268*s,-.296,.463),(.206*s,-.438,.548),(.08*s,-.537,.548)],
               [.079,.057,0],GOLD,7,n=6)
        # Stacked barrels: tapered breech, pressure sleeve and charged lens.
        x=.751*s
        m.tube([(.473*s,.015,-.09),(x,.03,.064),(x,-.001,.353)],
               [.237,.252,.241],IRON,7,n=8)
        m.disc((x,0,.205),.314,.31,RED,n=10,bevel=.04,rot=18)
        m.disc((x,0,.113),.327,.075,IRON,7,n=10,bevel=.015,rot=18)
        m.disc((x,0,.285),.323,.087,ORANGE,n=10,bevel=.019,rot=18)
        m.disc((x,0,.384),.266,.11,GOLD,7,n=10,bevel=.019,rot=18)
        m.disc((x,0,.471),.223,.164,INK,7,n=10,bevel=.022,rot=18)
        m.ring((x,0,.548),.183,.028,STEEL,7,n=10,k=5,rot=18)
        m.disc((x,0,.557),.144,.026,'ff4512',8,n=8,bevel=.005,rot=22.5)
        m.ell((x,0,.55),(.094,.094,.081),LIGHT,8,n=8,k=4)
    _shell(m,1,[(0,.519,.42),(.14,.328,.519),(0,.08,.562),(-.14,.328,.519)],
           (0,.284,.638),GOLD,WINE,.159,7)
    _shell(m,1,[(0,.43,.557),(.077,.32,.6),(0,.206,.616),(-.077,.32,.6)],
           (0,.317,.663),RED,WINE,.082)
    for i in range(2):
        m.plate([(-.119,-.173-i*.067),(0,-.21-i*.067),(.119,-.173-i*.067),
                 (.103,-.219-i*.067),(0,-.254-i*.067),(-.103,-.219-i*.067)],
                .559-i*.049,.112,'f15021',8,.008)


def _wings(m):
    for s in SIDES:
        def mirror(points):
            return [(s*x,y) for x,y in points]
        m.plate(mirror([(.318,.024),(.587,.402),(1.152,.701),(1.274,.193),
                        (1.22,-.291),(.808,-.805),(.564,-.427),(.414,-.129)]),
                -.058,.19,IRON,7,.044,INK)
        for i in range(3):
            dx=.025*i
            dy=.175*i
            m.plate(mirror([(.871+dx,-.62+dy),(.887+dx,-.494+dy),(1.152+dx,-.294+dy),
                            (1.107+dx,-.44+dy)]),-.012,.078,ORANGE if i<2 else YOLK,8,.012)
        # Hinged outer plates and the bright seam under each.
        outer=[(.431,.272,.098),(.664,.595,.155),(1.288,.976,-.102),
               (1.408,.371,.008),(1.223,.071,.107),(.662,-.202,.185),(.478,-.106,.18)]
        _shell(m,s,[(x,y-.073,z-.046) for x,y,z in outer],(.94,.236,.207),
               GOLD,WINE,.123,7)
        _shell(m,s,outer,(.921,.33,.34),RED,WINE,.122)
        _shell(m,s,[(.653,.476,.236),(.665,.614,.191),(1.288,.98,-.092),
                    (1.059,.612,.148),(.81,.449,.327)],(.835,.588,.267),ORANGE,RED,.07)
        # Gold chevron at the leading edge.
        _shell(m,s,[(1.148,.917,.054),(1.29,.992,-.065),(1.375,.526,.018),
                    (1.164,.685,.097),(.974,.595,.26)],(1.184,.783,.107),GOLD,WINE,.13,7)
        # Deep black V with a luminous inner stripe on each elytron.
        left=[(.765,.289,.323),(.917,.158,.327),(.956,.027,.258),(.795,.137,.304)]
        right=[(.917,.158,.327),(1.338,.536,.092),(1.25,.29,.149),(.956,.027,.258)]
        _shell(m,s,left,(.879,.15,.349),IRON,INK,.08,7)
        _shell(m,s,right,(1.04,.221,.288),IRON,INK,.08,7)
        _shell(m,s,[(.935,.194,.333),(1.291,.508,.142),(1.24,.398,.174),(.948,.14,.339)],
               (1.061,.265,.298),GOLD,WINE,.086,8)
        _shell(m,s,[(.799,.28,.343),(.935,.194,.333),(.948,.14,.339),(.812,.228,.349)],
               (.882,.207,.358),GOLD,WINE,.081,8)


def _monarch(m):
    _wings(m)
    m.ell((0,-.102,-.145),(.648,.804,.57),INK,7,n=16,k=8)
    m.ell((0,.222,.063),(.619,.517,.481),RED,n=16,k=8)
    _face(m,(0,.145,.417),(.597,.421,.267),3)
    for s in SIDES:
        _leg(m,s,(.316,-.294,-.084),(.69,-.316,.032),(.797,-.542,.224),(.643,-.703,.373),.141)
        _leg(m,s,(.232,-.612,-.18),(.435,-.722,-.107),(.508,-.97,.038),(.346,-1.114,.241),.146)
        _horn(m,s,[(.36,.228,.416,.106,.154),(.469,.328,.38,.191,.18),
                   (.591,.476,.303,.186,.167),(.623,.567,.297,.187,.171),
                   (.725,.787,.339,.153,.157),(.745,1.174,.539,0,0)],
              [(WINE,),(RED,),(IRON,7),(YOLK,7),(GOLD,7)])
        _shell(m,s,[(.023,.187,.716),(.143,.43,.634),(.527,.589,.394),
                    (.431,.351,.597)],(.25,.349,.681),GOLD,WINE,.16,7)
        # Swept cheek guards.
        _shell(m,s,[(.248,-.117,.593),(.465,.104,.572),(.582,.06,.392),
                    (.557,-.206,.33),(.326,-.388,.432)],
               (.435,-.106,.658),RED,WINE,.198)
        _shell(m,s,[(.27,-.085,.61),(.381,-.009,.643),(.404,-.196,.644),
                    (.191,-.334,.706)],(.263,-.176,.743),GOLD,'b83f16',.104,7)
        _shell(m,s,[(.264,-.108,.698),(.343,-.076,.682),(.301,-.197,.733),
                    (.152,-.275,.763)],(.249,-.183,.784),WHITE,GOLD,.094)
        # Chest guards flanking the turbine.
        _shell(m,s,[(.146,-.4,.327),(.542,-.233,.36),(.574,-.489,.293),
                    (.335,-.806,.143),(.152,-.658,.314)],(.392,-.497,.533),ORANGE,WINE,.245)
    m.plate([(-.187,-.075),(0,-.102),(.187,-.075),(.145,-.232),(0,-.275),(-.145,-.232)],
            .677,.178,IRON,7,bevel=.031,edge=INK)
    for i in (-1,0,1):
        m.disc((i*.076,-.18+.021*abs(i),.678),(.019,.057),.025,ORANGE,8,n=6,bevel=.008)
    _horn(m,1,[(0,.188,.658,.065,.059),(0,.443,.579,.27,.179),
               (0,.611,.562,.241,.22),(0,.703,.543,.178,.21),
               (0,.753,.558,.167,.196),(0,.777,.574,.288,.204),
               (0,1.435,.827,0,0)],
          [(RED,),(IRON,7),(GOLD,7),(ORANGE,),(ORANGE,),(GOLD,7)])
    _shell(m,1,[(0,1.302,.837),(.116,.851,.751),(0,.786,.803),(-.116,.851,.777)],
           (0,.93,.858),ORANGE,WINE,.112)
    _shell(m,1,[(0,.657,.833),(.154,.481,.784),(0,.262,.777),(-.154,.481,.784)],
           (0,.47,.896),ORANGE,WINE,.21)
    _shell(m,1,[(0,.586,.881),(.097,.481,.84),(0,.347,.851),(-.097,.481,.84)],
           (0,.477,.946),LIGHT,YOLK,.094,8)
    # Furnace. A cylindrical central socket with an incandescent cut crystal.
    m.disc((0,-.541,.294),.357,.328,IRON,7,n=12,bevel=.039)
    m.disc((0,-.541,.45),.315,.12,GOLD,7,n=12,bevel=.025)
    m.disc((0,-.541,.501),.275,.102,INK,2,n=12,bevel=.02)
    m.ring((0,-.541,.555),.21,.034,'ff4714',8,n=12,k=5)
    m.ell((0,-.541,.576),(.152,.175,.111),GOLD,6,n=8,k=4,smooth=False)
    _shell(m,1,[(0,-.405,.659),(.088,-.547,.66),(0,-.655,.66),(-.088,-.547,.66)],
           (0,-.531,.715),WHITE,YOLK,.064,8)


def _back(m,level):
    # Paired wing covers, seen when the models turn away from the player.
    start = len(m.parts)
    h = [0,.98,1,1.25][level]
    z = [0,.53,.626,.728][level]
    for s in SIDES:
        _shell(m,s,[(.024,.322*h,z*.827),(.268,.395*h,z*.62),(.58,.11*h,z*.48),
                    (.598,-.263*h,z*.458),(.357,-.545*h,z*.623),(.053,-.636*h,z*.696),
                    (.024,-.08*h,z*1.047)],(.3,-.106*h,z*1.091),RED if level>1 else 'ff8f16',WINE,.204)
        if level>=2:
            _shell(m,s,[(.042,.27*h,z*.89),(.28,.324*h,z*.772),(.473,.135*h,z*.751),
                        (.292,-.039*h,z*1.12),(.045,-.119*h,z*1.065)],(.236,.137*h,z*1.055),ORANGE,WINE,.11)
    if level==3:
        m.disc((0,-.036,.768),.353,.182,IRON,7,n=12,bevel=.05)
        m.ring((0,-.036,.849),.255,.037,ORANGE,8,n=12,k=5)
        for i in range(-1,2):
            m.disc((0,-.036+.099*i,.865),(.194-abs(i)*.055,.023),.052,YOLK,8,n=8,bevel=.012)
    for verts,*_ in m.parts[start:]:
        verts[:,0] *= -1
        verts[:,2] *= -1


def build(m,level):
    (_ram,_guard,_monarch)[level-1](m)
    _back(m,level)
