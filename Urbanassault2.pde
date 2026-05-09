// ╔══════════════════════════════════════════════════════════════╗
// ║   URBAN ASSAULT 2  —  Top-Down Shooter  |  Processing        ║
// ║                                                              ║
// ║  WASD        Move          Mouse       Aim                   ║
// ║  LMB         Shoot         R           Reload                ║
// ║  G           Grenade       SHIFT       Dash                  ║
// ║  Q / E       Prev/Next weapon                     ║
// ║  1 / 2 / 3 / 4   Switch weapon                              ║
// ║  P           Pause         ESC         Menu                  ║
// ╚══════════════════════════════════════════════════════════════╝

// ── Collections ──────────────────────────────────────────────
Player            player;
ArrayList<Enemy>    enemies   = new ArrayList<>();
ArrayList<Bullet>   bullets   = new ArrayList<>();
ArrayList<VFXLayer> vfx       = new ArrayList<>();
ArrayList<Building> buildings = new ArrayList<>();
ArrayList<Pickup>   pickups   = new ArrayList<>();
ArrayList<Grenade>  grenades  = new ArrayList<>();
ArrayList<Decal>    decals    = new ArrayList<>();  // persistent blood / craters

// ── Game state ───────────────────────────────────────────────
int   wave=0, score=0, kills=0, combo=0;
int   comboTimer=0;
float comboMult=1;
int   enemiesToSpawn=0, spawnTimer=0, waveBreak=0;
boolean gameOver=false, paused=false, gameStarted=false;

// ── Screen shake ─────────────────────────────────────────────
float shakeAmt=0;
float shakeX=0, shakeY=0;

// ── Camera ───────────────────────────────────────────────────
float camX=0, camY=0;

// ── World ────────────────────────────────────────────────────
final int WW=2000, WH=2000;

// ── Fonts ────────────────────────────────────────────────────
PFont fontMono, fontBig;

// ── Off-screen ground layer (drawn once) ─────────────────────
PGraphics groundLayer;

// ── Keys ─────────────────────────────────────────────────────
boolean[] held = new boolean[700];

// ─────────────────────────────────────────────────────────────
void setup() {
  size(960, 620);
  smooth(4);
  fontMono = createFont("Courier New Bold", 13, true);
  fontBig  = createFont("Arial Black", 14, true);
  textFont(fontMono);
  generateMap();
  bakeGround();
  initGame();
}

void initGame() {
  player = new Player(WW/2, WH/2);
  enemies.clear(); bullets.clear(); vfx.clear();
  pickups.clear(); grenades.clear(); decals.clear();
  wave=0; score=0; kills=0; combo=0; comboTimer=0; comboMult=1;
  gameOver=false; paused=false; shakeAmt=0;
  waveBreak=150;
  nextWave();
}

// ─────────────────────────────────────────────────────────────
void draw() {
  if (!gameStarted) { drawTitle(); return; }
  if (paused)       { drawPauseScreen(); return; }
  if (!gameOver)    update();
  renderAll();
  renderHUD();
  if (gameOver) drawGameOver();
}

// ─────────────────────────────────────────────────────────────
//  UPDATE
// ─────────────────────────────────────────────────────────────
void update() {
  // Shake decay
  shakeAmt *= 0.82f;
  shakeX = random(-shakeAmt, shakeAmt);
  shakeY = random(-shakeAmt, shakeAmt);

  player.update();
  updateCamera();

  // Combo timer
  if (comboTimer > 0) { comboTimer--; if (comboTimer==0) { combo=0; comboMult=1; } }

  // Wave management
  if (enemiesToSpawn > 0) {
    if (--spawnTimer <= 0) { spawnEnemy(); enemiesToSpawn--; spawnTimer = max(6,55-wave*3); }
  } else if (enemies.isEmpty() && waveBreak > 0) {
    waveBreak--;
    if (waveBreak <= 0) nextWave();
  }

  // Enemies
  for (int i=enemies.size()-1; i>=0; i--) {
    Enemy e = enemies.get(i);
    e.update();
    if (e.dead) {
      int pts = (int)(e.points * comboMult);
      score += pts;
      kills++;
      combo++;
      comboTimer = 180;
      comboMult = 1 + combo*0.1f;
      player.addXP(e.points/2);
      spawnPickup(e.x, e.y);
      doBloodExplosion(e.x, e.y, e.r);
      addShake(e.r > 20 ? 6 : 3);
      if (e.r > 20) spawnDecal(e.x, e.y, 1); // crater for big enemies
      enemies.remove(i);
    }
  }

  // Bullets
  for (int i=bullets.size()-1; i>=0; i--) {
    Bullet b = bullets.get(i);
    b.update();
    if (b.dead) { bullets.remove(i); continue; }
    if (b.fromPlayer) {
      for (int j=enemies.size()-1; j>=0; j--) {
        Enemy e = enemies.get(j);
        if (dist(b.x,b.y,e.x,e.y) < e.r) {
          e.hit(b.dmg);
          spawnImpact(b.x, b.y, false);
          b.dead = true; break;
        }
      }
    } else {
      if (!player.dashing && dist(b.x,b.y,player.x,player.y) < player.r) {
        player.hit(b.dmg);
        spawnImpact(b.x,b.y,true);
        addShake(4);
        b.dead = true;
      }
    }
    if (!b.dead) {
      for (Building bl : buildings) {
        if (b.x>bl.x&&b.x<bl.x+bl.w&&b.y>bl.y&&b.y<bl.y+bl.h) {
          spawnImpact(b.x,b.y,false);
          spawnDecal(b.x,b.y,2);
          b.dead=true; break;
        }
      }
    }
  }

  // Grenades
  for (int i=grenades.size()-1; i>=0; i--) {
    Grenade g = grenades.get(i);
    g.update();
    if (g.exploded) { grenades.remove(i); }
  }

  // Pickups
  for (int i=pickups.size()-1; i>=0; i--) {
    Pickup pk = pickups.get(i);
    pk.update();
    if (dist(pk.x,pk.y,player.x,player.y)<24) { pk.apply(player); pickups.remove(i); }
  }

  // VFX
  for (int i=vfx.size()-1; i>=0; i--) {
    vfx.get(i).update();
    if (vfx.get(i).dead()) vfx.remove(i);
  }

  if (player.hp <= 0) gameOver = true;
}

void updateCamera() {
  float tx = player.x - width/2f;
  float ty = player.y - height/2f;
  tx = constrain(tx, 0, WW-width);
  ty = constrain(ty, 0, WH-height);
  camX += (tx-camX)*0.1f;
  camY += (ty-camY)*0.1f;
}

// ─────────────────────────────────────────────────────────────
//  WAVES
// ─────────────────────────────────────────────────────────────
void nextWave() {
  wave++;
  enemiesToSpawn = 5 + wave*3;
  spawnTimer = 50;
  waveBreak  = 200;
  // Refill some ammo
  for (Weapon w : player.weapons) w.ammo = min(w.ammo + w.maxMag*2, w.maxMag*8);
  // Announce
  addFloatingText(WW/2f, WH/2f, "WAVE "+wave, color(255,220,60), 80);
}

void spawnEnemy() {
  float ex, ey;
  // keep away from player
  do {
    int side = (int)random(4);
    if (side==0)      { ex=random(WW); ey=random(60); }
    else if (side==1) { ex=random(WW); ey=WH-random(60); }
    else if (side==2) { ex=random(60); ey=random(WH); }
    else              { ex=WW-random(60); ey=random(WH); }
  } while (dist(ex,ey,player.x,player.y)<200);

  int t;
  float r = random(1);
  if      (wave<3)           t=0;
  else if (wave<5)           t=(r<0.7f)?0:1;
  else if (wave<8)           t=(r<0.5f)?0:(r<0.8f)?1:2;
  else                       t=(r<0.35f)?0:(r<0.6f)?1:(r<0.8f)?2:3;
  if (wave>=10 && r<0.08f)   t=4; // sniper
  enemies.add(new Enemy(ex,ey,t));
}

// ─────────────────────────────────────────────────────────────
//  MAP
// ─────────────────────────────────────────────────────────────
void generateMap() {
  buildings.clear();
  int block=220, road=44;
  for (int bx=0; bx<WW; bx+=block) {
    for (int by=0; by<WH; by+=block) {
      int inner=block-road*2;
      int numB=(int)random(1,4);
      if (numB==1) {
        buildings.add(new Building(bx+road,by+road,inner,inner,(int)random(5)));
      } else if (numB==2) {
        int h2=inner/2-4;
        buildings.add(new Building(bx+road,      by+road,inner,h2,(int)random(5)));
        buildings.add(new Building(bx+road,by+road+h2+8,inner,h2,(int)random(5)));
      } else {
        int w2=inner/2-4;
        buildings.add(new Building(bx+road,      by+road,w2,inner,(int)random(5)));
        buildings.add(new Building(bx+road+w2+8, by+road,w2,inner,(int)random(5)));
      }
    }
  }
}

void bakeGround() {
  groundLayer = createGraphics(WW, WH);
  groundLayer.beginDraw();
  // Asphalt
  groundLayer.background(38, 38, 42);
  // Sidewalk blocks
  groundLayer.stroke(50,50,54);
  groundLayer.strokeWeight(1);
  for (int x=0;x<WW;x+=220) { groundLayer.line(x,0,x,WH); }
  for (int y=0;y<WH;y+=220) { groundLayer.line(0,y,WW,y); }
  // Road centre lines
  groundLayer.stroke(75,70,35,150);
  groundLayer.strokeWeight(2);
  for (int x=110;x<WW;x+=220) for (int y=0;y<WH;y+=28) groundLayer.line(x,y,x,y+14);
  for (int y=110;y<WH;y+=220) for (int x=0;x<WW;x+=28) groundLayer.line(x,y,x+14,y);
  // Pavement texture dots
  groundLayer.noStroke();
  randomSeed(42);
  for (int i=0;i<2000;i++) {
    groundLayer.fill(random(30,50),random(30,50),random(35,55),60);
    float px=random(WW),py=random(WH);
    groundLayer.ellipse(px,py,random(2,6),random(2,6));
  }
  groundLayer.endDraw();
}

// ─────────────────────────────────────────────────────────────
//  RENDER
// ─────────────────────────────────────────────────────────────
void renderAll() {
  pushMatrix();
  translate(-camX+shakeX, -camY+shakeY);

  // Ground
  image(groundLayer, 0, 0);

  // Decals (blood pools, bullet holes)
  for (Decal d : decals) d.draw();

  // Buildings
  for (Building b : buildings) b.draw();

  // Pickup glow (drawn below pickups)
  for (Pickup pk : pickups) pk.drawGlow();

  // VFX (under entities)
  for (VFXLayer v : vfx) if (!v.above) v.draw();

  // Grenades
  for (Grenade g : grenades) g.draw();

  // Entities
  for (Enemy e : enemies) e.draw();
  for (Pickup pk : pickups) pk.draw();
  player.draw();
  for (Bullet b : bullets) b.draw();

  // VFX (above entities)
  for (VFXLayer v : vfx) if (v.above) v.draw();

  popMatrix();
}

// ─────────────────────────────────────────────────────────────
//  HUD
// ─────────────────────────────────────────────────────────────
void renderHUD() {
  textFont(fontMono);

  // ── Top bar ──────────────────────────────────────────────
  noStroke(); fill(0,0,0,180);
  rect(0,0,width,52);

  // HP
  float hpPct = (float)player.hp/player.maxHp;
  drawBar(16,12,180,18, hpPct,
    color(lerp(220,40,1-hpPct),lerp(30,210,hpPct),40),
    color(50,15,15), "HP  "+player.hp+"/"+player.maxHp);

  // XP bar
  float xpPct = (float)player.xp/player.xpNext;
  drawBar(16,34,180,10, xpPct,
    color(80,140,255), color(20,30,60), "LVL "+player.level);

  // Armor
  if (player.armor > 0) {
    float arPct = (float)player.armor/player.maxArmor;
    drawBar(16,48,180,6, arPct, color(100,200,255), color(20,40,60), "");
  }

  // Weapon panel
  textFont(fontMono);
  for (int i=0; i<player.weapons.length; i++) {
    int wx = 218 + i*120;
    boolean active = (i==player.curWeapon);
    noStroke();
    fill(active ? color(40,80,160,220) : color(25,25,35,200));
    rect(wx,8,112,40,5);
    if (active) { stroke(80,160,255,200); strokeWeight(1.5f); noFill(); rect(wx,8,112,40,5); }
    Weapon w = player.weapons[i];
    fill(active ? color(220,240,255) : color(130,130,150));
    textSize(11); textAlign(LEFT);
    text((i+1)+" "+w.name, wx+6, 24);
    if (active) {
      color ac = w.reloading ? color(255,180,40) : color(160,220,160);
      fill(ac); textSize(10);
      text(w.reloading ? "RELOADING" : w.mag+"/"+w.ammo, wx+6, 40);
    }
  }

  // Grenade count
  int gx = 218+player.weapons.length*120+8;
  fill(40,40,50,200); noStroke();
  rect(gx,8,60,40,5);
  fill(255,160,40); textSize(11); textAlign(LEFT);
  text("G:"+player.grenades, gx+6, 24);
  fill(120,120,140); textSize(9);
  text("[G] throw", gx+6, 38);

  // Score / wave / kills
  textAlign(RIGHT);
  fill(255,210,60); textSize(15);
  text(nf(score,7), width-16, 22);
  fill(160,190,255); textSize(11);
  text("WAVE "+wave+"  KILLS "+kills, width-16, 40);

  // Dash cooldown indicator
  if (player.dashCooldown > 0) {
    float pct = 1f - (float)player.dashCooldown/player.DASH_CD;
    drawBar(width-196,48,180,6, pct, color(180,80,255), color(40,20,60), "");
  }

  // ── Combo ────────────────────────────────────────────────
  if (combo > 1) {
    float ca = min((float)comboTimer/60f, 1f);
    fill(255, 180, 40, ca*220);
    textSize(14+combo/2); textAlign(CENTER);
    text("x"+nf(comboMult,1,1)+" COMBO!", width/2, 44);
  }

  // ── Bottom bar ──────────────────────────────────────────
  noStroke(); fill(0,0,0,170);
  rect(0,height-36,width,36);
  fill(100,100,120); textSize(10); textAlign(LEFT);
  text("WASD move  |  Mouse aim  |  LMB shoot  |  R reload  |  G grenade  |  SHIFT dash  |  1-4 weapons", 16, height-14);

  // Wave status
  textAlign(RIGHT);
  if (enemiesToSpawn>0)       { fill(255,120,60);  text("Incoming: "+enemiesToSpawn+"  Active: "+enemies.size(), width-16, height-14); }
  else if (!enemies.isEmpty()){ fill(255,210,80);  text("Enemies: "+enemies.size()+"  — clear them!", width-16, height-14); }
  else                        { fill(100,255,140); text("Wave "+wave+" cleared! Next in "+(waveBreak/60+1)+"s", width-16, height-14); }

  // ── Minimap ──────────────────────────────────────────────
  drawMinimap();
}

void drawBar(int x, int y, int w, int h, float pct,
             color fill1, color bg, String label) {
  noStroke();
  fill(bg); rect(x,y,w,h,3);
  fill(fill1); rect(x,y,w*pct,h,3);
  if (label.length()>0) {
    fill(255,255,255,200); textSize(10); textAlign(LEFT);
    text(label, x+3, y+h-2);
  }
}

void drawMinimap() {
  int mx=width-110, my=height-110, mw=100, mh=100;
  // Background
  noStroke(); fill(0,0,0,160); rect(mx-2,my-2,mw+4,mh+4,4);
  fill(20,22,28,200); rect(mx,my,mw,mh,3);
  // Buildings
  fill(60,60,70,180);
  for (Building b : buildings) {
    float bx=mx+b.x/WW*mw, by2=my+b.y/WH*mh;
    float bw=b.w/WW*mw,    bh=b.h/WH*mh;
    rect(bx,by2,bw,bh);
  }
  // Enemies
  noStroke(); fill(220,60,60);
  for (Enemy e : enemies) {
    float ex=mx+e.x/WW*mw, ey=my+e.y/WH*mh;
    ellipse(ex,ey,3,3);
  }
  // Player
  fill(80,200,255);
  ellipse(mx+player.x/WW*mw, my+player.y/WH*mh, 5,5);
  // Border
  noFill(); stroke(80,100,140,180); strokeWeight(1);
  rect(mx,my,mw,mh,3);
}

// ─────────────────────────────────────────────────────────────
//  SCREENS
// ─────────────────────────────────────────────────────────────
void drawTitle() {
  background(18,18,22);
  stroke(35,35,42); strokeWeight(1);
  for (int x=0;x<width;x+=40) line(x,0,x,height);
  for (int y=0;y<height;y+=40) line(0,y,width,y);
  // Ambient particles
  noStroke(); randomSeed(frameCount/4);
  for (int i=0;i<12;i++) {
    float px=random(width),py=random(height);
    fill(255,80+random(80),30,random(30,80));
    ellipse(px,py,random(2,8),random(2,8));
  }
  textAlign(CENTER);
  for (int g=6;g>=0;g--) {
    fill(255,90+g*15,30,35/(g+1));
    textFont(fontBig); textSize(74+g);
    text("URBAN ASSAULT", width/2, height/2-70);
  }
  fill(255,170,40); textFont(fontBig); textSize(74);
  text("URBAN ASSAULT", width/2, height/2-70);
  fill(200,210,240); textFont(fontMono); textSize(14);
  text("TACTICAL TOP-DOWN SHOOTER  v2.0", width/2, height/2-30);

  // Controls grid
  fill(0,0,0,140); noStroke();
  rect(width/2-220, height/2-10, 440, 100, 8);
  String[] keys2 = {"WASD","Mouse","L-Click","R","G","SHIFT","1-4","P"};
  String[] acts  = {"Move","Aim","Shoot","Reload","Grenade","Dash","Weapons","Pause"};
  for (int i=0;i<8;i++) {
    int col=i%4, row=i/4;
    int kx=width/2-200+col*110, ky=height/2+12+row*36;
    fill(50,80,140); noStroke(); rect(kx,ky,50,20,4);
    fill(180,210,255); textSize(11); textAlign(CENTER);
    text(keys2[i], kx+25, ky+14);
    fill(160,170,190); textSize(10);
    text(acts[i], kx+25, ky+30);
  }

  float pulse=sin(frameCount*0.07f)*0.5f+0.5f;
  fill(255,220,80,(int)(140+pulse*115));
  textSize(17);
  text("— PRESS  ENTER  TO  DEPLOY —", width/2, height/2+125);
  fill(80,80,100); textSize(10);
  text("Urban Assault 2  |  Processing Edition", width/2, height-18);
}

void drawPauseScreen() {
  renderAll(); renderHUD();
  fill(0,0,0,170); noStroke(); rect(0,0,width,height);
  textAlign(CENTER);
  fill(255,220,80); textFont(fontBig); textSize(52);
  text("PAUSED", width/2, height/2-10);
  fill(160,190,255); textFont(fontMono); textSize(15);
  text("Press P to resume   |   ESC for menu", width/2, height/2+35);
}

void drawGameOver() {
  fill(0,0,0,185); noStroke(); rect(0,0,width,height);
  textAlign(CENTER);
  for (int g=5;g>=0;g--) {
    fill(220,40,40,45/(g+1));
    textFont(fontBig); textSize(64+g*2);
    text("YOU DIED", width/2, height/2-50);
  }
  fill(220,60,60); textFont(fontBig); textSize(64);
  text("YOU DIED", width/2, height/2-50);
  fill(255,200,60); textFont(fontMono); textSize(18);
  text("Score: "+score+"   Wave: "+wave+"   Kills: "+kills, width/2, height/2+10);
  fill(120,180,120); textSize(14);
  text("Press  R  to deploy again", width/2, height/2+50);
}

// ─────────────────────────────────────────────────────────────
//  VFX HELPERS
// ─────────────────────────────────────────────────────────────
void spawnImpact(float x, float y, boolean blood) {
  color c = blood ? color(200,20,20) : color(255,200,100);
  for (int i=0;i<8;i++) {
    float a=random(TWO_PI), s=random(1,4);
    vfx.add(new Spark(x,y,cos(a)*s,sin(a)*s,c,random(3,6),0.15f));
  }
}

void doBloodExplosion(float x, float y, float r) {
  for (int i=0;i<30;i++) {
    float a=random(TWO_PI), s=random(1,5+r*0.1f);
    vfx.add(new Spark(x,y,cos(a)*s,sin(a)*s,color(180,10,10),random(4,10),0.03f));
  }
  decals.add(new Decal(x,y,0,random(r,r*2.5f)));
  if (decals.size() > 120) decals.remove(0);
}

void spawnDecal(float x, float y, int t) {
  decals.add(new Decal(x,y,t,random(6,14)));
  if (decals.size()>120) decals.remove(0);
}

void addShake(float amt) { shakeAmt = max(shakeAmt, amt); }
void addFloatingText(float x, float y, String s, color c, int life) {
  vfx.add(new FloatText(x,y,s,c,life));
}

void spawnPickup(float x, float y) {
  if (random(1)<0.25f) pickups.add(new Pickup(x,y,(int)random(4)));
}

// ─────────────────────────────────────────────────────────────
//  INPUT
// ─────────────────────────────────────────────────────────────
void keyPressed() {
  if (keyCode<held.length) held[keyCode]=true;
  if (!gameStarted && keyCode==ENTER) { gameStarted=true; return; }
  if (key=='r'||key=='R') { if (gameOver) initGame(); else player.reload(); return; }
  if (key=='p'||key=='P') { if (!gameOver) paused=!paused; return; }
  if (keyCode==ESC) { if (!gameOver) { gameStarted=false; paused=false; } key=0; return; }
  if (key=='g'||key=='G') player.throwGrenade();
  if (key=='1') player.switchWeapon(0);
  if (key=='2') player.switchWeapon(1);
  if (key=='3') player.switchWeapon(2);
  if (key=='4') player.switchWeapon(3);
  if (key=='q'||key=='Q') player.switchWeapon((player.curWeapon+player.weapons.length-1)%player.weapons.length);
  if (key=='e'||key=='E') player.switchWeapon((player.curWeapon+1)%player.weapons.length);
}
void keyReleased() { if (keyCode<held.length) held[keyCode]=false; }
boolean kd(int c)  { return c<held.length && held[c]; }
boolean kd(char c) { return kd((int)Character.toUpperCase(c)); }

void mousePressed() {
  if (!gameStarted||gameOver||paused) return;
  if (mouseButton==LEFT) player.tryShoot();
}

// ─────────────────────────────────────────────────────────────
//  ██ WEAPON
// ─────────────────────────────────────────────────────────────
class Weapon {
  String name;
  int mag, maxMag, ammo, dmg, pellets;
  float spread, fireRate, reloadTime;
  int cooldown, reloadTimer;
  boolean reloading, auto;
  color bulletCol;

  Weapon(String nm,int mg,int am,int d,int pel,float sp,float fr,float rt,boolean au,color bc){
    name=nm;mag=mg;maxMag=mg;ammo=am;dmg=d;pellets=pel;
    spread=sp;fireRate=fr;reloadTime=rt;auto=au;bulletCol=bc;
    cooldown=0;reloadTimer=0;reloading=false;
  }
  void update(){
    if(cooldown>0) cooldown--;
    if(reloading){ if(--reloadTimer<=0){ int take=min(maxMag-mag,ammo); mag+=take; ammo-=take; reloading=false; } }
  }
  boolean canFire(){ return cooldown<=0 && mag>0 && !reloading; }
  void fire(float x,float y,float angle){
    if(!canFire()) return;
    for(int i=0;i<pellets;i++){
      float a=angle+random(-spread,spread);
      bullets.add(new Bullet(x,y,cos(a)*13,sin(a)*13,dmg,true,bulletCol));
    }
    mag--;
    cooldown=(int)fireRate;
    if(mag==0) startReload();
  }
  void startReload(){ if(reloading||ammo==0) return; reloading=true; reloadTimer=(int)reloadTime; }
}

// ─────────────────────────────────────────────────────────────
//  ██ PLAYER
// ─────────────────────────────────────────────────────────────
class Player {
  float x, y, angle;
  float vx, vy;
  float r = 15;
  int hp, maxHp, armor, maxArmor;
  int xp, xpNext, level;
  Weapon[] weapons;
  int curWeapon=0;
  int grenades=3;

  // Dash
  boolean dashing=false;
  int dashTimer=0;
  float dashVX, dashVY;
  int dashCooldown=0;
  final int DASH_CD=90, DASH_DUR=12;

  // Footstep anim
  int footFrame=0, footTimer=0;
  // Hurt flash
  int hurtFlash=0;
  // Muzzle
  int muzzleFlash=0;

  Player(float x, float y) {
    this.x=x; this.y=y;
    hp=maxHp=150; armor=0; maxArmor=80;
    xp=0; xpNext=200; level=1;
    weapons=new Weapon[]{
      new Weapon("PISTOL",  15, 90, 22, 1, 0.035f,10, 45, false, color(255,240,80)),
      new Weapon("SHOTGUN",  6, 42, 14, 8, 0.21f, 32,100, false, color(255,140,40)),
      new Weapon("SMG",     35,210, 10, 1, 0.09f,  4, 55, true,  color(80,220,255)),
      new Weapon("RIFLE",   20,120, 38, 1, 0.018f,18, 80, false, color(180,255,120))
    };
  }

  void update() {
    // Aim
    angle = atan2((mouseY+camY)-y, (mouseX+camX)-x);

    if (dashing) {
      x+=dashVX; y+=dashVY;
      dashTimer--;
      if (dashTimer<=0) { dashing=false; }
    } else {
      // Move
      float spd = (kd('w')||kd(UP)||kd('s')||kd(DOWN)||kd('a')||kd(LEFT)||kd('d')||kd(RIGHT)) ? 3.6f : 0;
      float mvX=0, mvY=0;
      if (kd('w')||kd(UP))    mvY=-1;
      if (kd('s')||kd(DOWN))  mvY= 1;
      if (kd('a')||kd(LEFT))  mvX=-1;
      if (kd('d')||kd(RIGHT)) mvX= 1;
      float ml=sqrt(mvX*mvX+mvY*mvY);
      if (ml>0){ mvX/=ml; mvY/=ml; }
      vx=mvX*spd; vy=mvY*spd;

      // Dash trigger
      if ((kd(SHIFT)||kd(16)) && dashCooldown<=0 && ml>0) {
        dashing=true; dashTimer=DASH_DUR;
        dashVX=mvX*9; dashVY=mvY*9;
        dashCooldown=DASH_CD;
        // Dash VFX
        for (int i=0;i<12;i++) {
          float a=random(TWO_PI);
          vfx.add(new Spark(x,y,cos(a)*3,sin(a)*3,color(160,80,255),4,0.08f));
        }
      }

      x+=vx; y+=vy;
    }
    if (dashCooldown>0) dashCooldown--;

    // Collide buildings
    for (Building b : buildings) {
      float ox=x-constrain(x,b.x,b.x+b.w);
      float oy=y-constrain(y,b.y,b.y+b.h);
      float od=sqrt(ox*ox+oy*oy);
      if (od<r && od>0){ x+=ox/od*(r-od+1); y+=oy/od*(r-od+1); }
    }
    x=constrain(x,0,WW); y=constrain(y,0,WH);

    // Footstep
    if ((abs(vx)+abs(vy))>0.1f || dashing) { if(++footTimer>8){ footFrame=(footFrame+1)%4; footTimer=0; } }

    // Weapon update
    for (Weapon w : weapons) w.update();
    if (hurtFlash>0) hurtFlash--;
    if (muzzleFlash>0) muzzleFlash--;

    // Auto fire
    if (mousePressed && mouseButton==LEFT && weapons[curWeapon].auto) tryShoot();
  }

  void tryShoot() {
    Weapon w=weapons[curWeapon];
    w.fire(x+cos(angle)*16, y+sin(angle)*16, angle);
    if (w.canFire()||w.mag>0) muzzleFlash=4;
  }

  void reload() { weapons[curWeapon].startReload(); }
  void switchWeapon(int i){ if(i>=0&&i<weapons.length) curWeapon=i; }

  void hit(int dmg) {
    if (armor>0) {
      int ab=min(armor,dmg); armor-=ab; dmg-=ab;
    }
    hp=max(0,hp-dmg);
    hurtFlash=12;
  }

  void addXP(int amt) {
    xp+=amt;
    while(xp>=xpNext) {
      xp-=xpNext; level++;
      xpNext=(int)(xpNext*1.4f);
      maxHp+=20; hp=min(hp+30,maxHp);
      grenades=min(grenades+1,8);
      addFloatingText(x,y-30,"LEVEL UP!", color(255,220,60),90);
      addShake(5);
    }
  }

  void throwGrenade() {
    if (grenades<=0) return;
    grenades--;
    float tx=(mouseX+camX), ty=(mouseY+camY);
    grenades_.add(new Grenade(x,y,tx,ty));
  }

  // ── Draw player as detailed soldier ──────────────────────
  void draw() {
    // Shadow
    noStroke(); fill(0,0,0,70);
    ellipse(x+4,y+5,r*2.6f,r*2f);

    // Hurt tint
    if (hurtFlash>0 && (hurtFlash/2)%2==0) {
      noStroke(); fill(255,50,50,80);
      ellipse(x,y,r*3,r*3);
    }

    // Dash afterimages
    if (dashing) {
      for (int i=1;i<=3;i++) {
        float ax=x-dashVX*i*0.25f, ay=y-dashVY*i*0.25f;
        noStroke(); fill(160,80,255,40/(i+1));
        ellipse(ax,ay,r*2,r*2);
      }
    }

    pushMatrix();
    translate(x,y);

    // ── LEGS (animated) ─────────────────────────────────
    float legSwing = sin(footFrame*HALF_PI)*4;
    noStroke(); fill(35,55,90);
    // Left leg
    pushMatrix(); translate(-4, 4+legSwing);
    rect(-4,-5,8,12,3); popMatrix();
    // Right leg
    pushMatrix(); translate(4, 4-legSwing);
    rect(-4,-5,8,12,3); popMatrix();

    // ── BODY (rotates to face mouse) ─────────────────────
    rotate(angle);

    // Tactical vest / torso
    fill(45,70,115);
    stroke(65,100,165); strokeWeight(1.5f);
    rect(-9,-10,18,20,5);

    // Vest plate (center)
    fill(55,85,135);
    noStroke();
    rect(-6,-8,12,14,3);

    // Vest pouches
    fill(40,60,95);
    rect(-8,-5,4,7,2);
    rect(4,-5,4,7,2);

    // Shoulders / arms
    fill(50,75,120);
    stroke(70,100,155); strokeWeight(1);
    ellipse(-10,-2,10,8);
    ellipse(10,-2,10,8);

    // Arm holding gun (right side in local space)
    fill(60,90,130);
    noStroke();
    rect(8,-3,10,6,2);

    // Helmet / head
    fill(40,62,100);
    stroke(60,90,140); strokeWeight(1.5f);
    ellipse(0,-8,20,18);

    // Helmet brim
    fill(35,55,88); noStroke();
    rect(-11,-12,22,5,2);

    // Visor / face strip
    fill(20,30,50,200);
    rect(-7,-9,14,6,2);

    // Visor glint
    fill(80,140,255,180);
    rect(-6,-8,4,3,1);

    // ── GUN ──────────────────────────────────────────────
    Weapon w=weapons[curWeapon];
    float gLen = (curWeapon==1)?18:(curWeapon==3)?26:22;
    float gH   = (curWeapon==1)?6:4;
    fill(55,55,60); noStroke();
    rect(10,-gH/2,gLen,gH,2);
    // Barrel tip
    fill(40,40,45);
    rect(10+gLen-4,-gH/2,5,gH,1);
    // Muzzle flash
    if (muzzleFlash>0) {
      float mfA=muzzleFlash/4f;
      fill(255,240,100,mfA*200); noStroke();
      ellipse(10+gLen+6,0,16*mfA,16*mfA);
      fill(255,180,40,mfA*150);
      ellipse(10+gLen+6,0,8*mfA,8*mfA);
    }
    // Magazine
    fill(45,45,50);
    rect(16,gH/2,7,8,1);

    // Scope (rifle only)
    if (curWeapon==3) {
      fill(35,35,40);
      rect(18,-gH/2-5,10,5,1);
      fill(20,60,90);
      ellipse(23,-gH/2-2,6,6);
    }

    popMatrix();

    // Aim laser dot (thin)
    stroke(red(weapons[curWeapon].bulletCol), green(weapons[curWeapon].bulletCol),
           blue(weapons[curWeapon].bulletCol), 60);
    strokeWeight(0.5f);
    float lx=x+cos(angle)*18, ly=y+sin(angle)*18;
    float ex2=x+cos(angle)*120, ey2=y+sin(angle)*120;
    line(lx,ly,ex2,ey2);
    // Dot
    noStroke(); fill(red(weapons[curWeapon].bulletCol), green(weapons[curWeapon].bulletCol),
                     blue(weapons[curWeapon].bulletCol), 180);
    ellipse(ex2,ey2,4,4);
  }
}

// helper alias for grenade list (can't use 'grenades' in Player)
ArrayList<Grenade> grenades_ = grenades;

// ─────────────────────────────────────────────────────────────
//  ██ ENEMY
// ─────────────────────────────────────────────────────────────
class Enemy {
  float x, y, angle, speed;
  int hp, maxHp, r, dmg, points, type;
  boolean dead=false;
  int shootCooldown, shootRate;
  color bodyCol, accentCol, helmetCol;
  int alertTimer=60;
  int hurtTimer=0;
  String label;
  int footFrame=0, footTimer=0;
  // Sniper: needs line-of-sight delay
  int sniperCharge=0;

  Enemy(float ex, float ey, int t) {
    x=ex; y=ey; type=t;
    switch(t){
      case 0: hp=50;  maxHp=50;  speed=1.5f; r=13; dmg=9;  points=100; shootRate=80;  label="GRUNT";
              bodyCol=color(140,50,50); accentCol=color(200,80,80); helmetCol=color(100,35,35); break;
      case 1: hp=160; maxHp=160; speed=0.85f;r=20; dmg=16; points=300; shootRate=60;  label="HEAVY";
              bodyCol=color(80,50,130); accentCol=color(130,90,200); helmetCol=color(55,35,95); break;
      case 2: hp=30;  maxHp=30;  speed=2.8f; r=10; dmg=6;  points=180; shootRate=110; label="RUNNER";
              bodyCol=color(50,130,80); accentCol=color(80,200,120); helmetCol=color(35,90,55); break;
      case 3: hp=600; maxHp=600; speed=1.0f; r=28; dmg=22; points=1200;shootRate=40;  label="BOSS";
              bodyCol=color(160,90,20); accentCol=color(240,150,40); helmetCol=color(100,60,12); break;
      case 4: hp=40;  maxHp=40;  speed=0.6f; r=12; dmg=35; points=400; shootRate=150; label="SNIPER";
              bodyCol=color(60,80,60); accentCol=color(100,140,90); helmetCol=color(40,60,40); break;
    }
    shootCooldown=(int)random(shootRate);
  }

  void update() {
    float dx=player.x-x, dy=player.y-y;
    float d=dist(x,y,player.x,player.y);
    angle=atan2(dy,dx);

    // Steering
    float sx2=cos(angle)*speed, sy2=sin(angle)*speed;
    // Avoid buildings
    for (Building b : buildings) {
      float ox=x-constrain(x,b.x-6,b.x+b.w+6);
      float oy=y-constrain(y,b.y-6,b.y+b.h+6);
      float od=sqrt(ox*ox+oy*oy);
      if (od<r+14 && od>0){ sx2+=ox/od*3.5f; sy2+=oy/od*3.5f; }
    }
    // Avoid enemies
    for (Enemy e : enemies) {
      if (e==this) continue;
      float ex2=x-e.x, ey2=y-e.y;
      float ed=sqrt(ex2*ex2+ey2*ey2);
      if (ed<r+e.r+6 && ed>0){ sx2+=ex2/ed*2; sy2+=ey2/ed*2; }
    }
    float sl=sqrt(sx2*sx2+sy2*sy2);
    if (sl>0) { x+=sx2/sl*speed; y+=sy2/sl*speed; }
    x=constrain(x,0,WW); y=constrain(y,0,WH);
    if (footTimer++>6){ footFrame=(footFrame+1)%4; footTimer=0; }
    if (hurtTimer>0) hurtTimer--;
    if (alertTimer>0){ alertTimer--; return; }

    // Shoot
    if (d<(type==4?700:380)) {
      shootCooldown--;
      if (shootCooldown<=0) {
        float spread=(type==2)?0.18f:(type==4)?0.005f:0.1f;
        if (type==4) {
          // Sniper: charge then fire
          sniperCharge++;
          if (sniperCharge>=40) {
            float sa=angle+random(-spread,spread);
            bullets.add(new Bullet(x,y,cos(sa)*16,sin(sa)*16,dmg,false,color(180,255,120)));
            sniperCharge=0; shootCooldown=shootRate+(int)random(30);
          }
        } else {
          int shots=(type==1)?3:1;
          for (int i=0;i<shots;i++){
            float sa=angle+random(-spread,spread);
            bullets.add(new Bullet(x,y,cos(sa)*8,sin(sa)*8,dmg,false,color(255,80,80)));
          }
          shootCooldown=shootRate+(int)random(20);
        }
      }
    }
  }

  void hit(int dmg) { hp-=dmg; hurtTimer=8; if(hp<=0) dead=true; }

  void draw() {
    // Alert
    if (alertTimer>0) {
      float aa=map(alertTimer,0,60,255,0);
      noStroke(); fill(255,220,50,aa);
      textAlign(CENTER); textSize(16); text("!",x,y-r-8);
    }
    // Sniper charge indicator
    if (type==4 && sniperCharge>0) {
      stroke(180,255,120,(float)sniperCharge/40*200);
      strokeWeight(1); noFill();
      ellipse(x,y,r*2+8+sniperCharge,r*2+8+sniperCharge);
    }

    // Shadow
    noStroke(); fill(0,0,0,65);
    ellipse(x+3,y+5,r*2.4f,r*2f);

    pushMatrix();
    translate(x,y);

    // Hurt flash
    if (hurtTimer>0 && (hurtTimer/2)%2==0) {
      noStroke(); fill(255,100,100,120);
      ellipse(0,0,r*2.5f,r*2.5f);
    }

    // ── LEGS ────────────────────────────────────────────
    float ls=sin(footFrame*HALF_PI)*3;
    noStroke(); fill(lerpColor(bodyCol, color(20,20,25), 0.5f));
    pushMatrix(); translate(-3,4+ls); rect(-3,-4,7,10,2); popMatrix();
    pushMatrix(); translate(3,4-ls); rect(-3,-4,7,10,2); popMatrix();

    rotate(angle);

    // ── BODY ────────────────────────────────────────────
    fill(bodyCol); stroke(accentCol); strokeWeight(1.5f);
    if (type==3) {
      // Boss: bulky hexagon
      beginShape();
      for (int i=0;i<6;i++){
        float a=i*TWO_PI/6-PI/6;
        vertex(cos(a)*r, sin(a)*r);
      }
      endShape(CLOSE);
      // Boss shoulder pads
      fill(accentCol); noStroke();
      ellipse(-r*0.8f,0,r*0.7f,r*0.7f);
      ellipse(r*0.8f,0,r*0.7f,r*0.7f);
    } else {
      ellipse(0,0,r*2,r*2);
    }

    // Chest detail
    fill(lerpColor(bodyCol,color(255),0.15f)); noStroke();
    rect(-r*0.4f,-r*0.5f,r*0.8f,r*0.7f,2);

    // Shoulder
    fill(lerpColor(bodyCol,color(0),0.2f)); noStroke();
    ellipse(-r*0.7f,r*0.1f,r*0.5f,r*0.4f);

    // Gun barrel
    fill(55,55,60); noStroke();
    float gL=(type==1)?r*1.8f:(type==4)?r*2.4f:r*1.4f;
    rect(r*0.3f,-2,gL,4,1);
    if (type==4) { fill(35,35,40); rect(r*0.3f+gL-4,-3,6,6,1); }

    // ── HELMET ──────────────────────────────────────────
    fill(helmetCol); stroke(lerpColor(helmetCol,color(255),0.2f)); strokeWeight(1);
    ellipse(0,-r*0.4f,r*1.4f,r*1.3f);
    // Visor
    fill(15,25,40,210); noStroke();
    arc(0,-r*0.4f,r*1.2f,r*0.9f,-PI+0.3f,-0.3f);
    // Visor glint
    fill(red(accentCol),green(accentCol),blue(accentCol),120);
    ellipse(-r*0.1f,-r*0.55f,r*0.3f,r*0.2f);

    // Eyes for type 0/2 (visible)
    if (type!=3 && type!=4) {
      fill(255,220,40); noStroke();
      ellipse(r*0.3f,-r*0.35f,3,3);
      ellipse(r*0.3f,-r*0.25f,3,3);
    }

    popMatrix();

    // HP bar
    if (hp<maxHp) {
      float bw=r*2.8f;
      noStroke(); fill(60,15,15);
      rect(x-bw/2,y-r-12,bw,6,2);
      fill(lerpColor(color(220,60,60),color(80,220,60),(float)hp/maxHp));
      rect(x-bw/2,y-r-12,bw*(float)hp/maxHp,6,2);
    }
    // Label
    fill(accentCol,200); textSize(9); textAlign(CENTER);
    text(label,x,y-r-14);
  }
}

// ─────────────────────────────────────────────────────────────
//  ██ BULLET
// ─────────────────────────────────────────────────────────────
class Bullet {
  float x, y, vx, vy;
  int dmg, life;
  boolean fromPlayer, dead;
  color col;

  Bullet(float x,float y,float vx,float vy,int dmg,boolean fp,color c){
    this.x=x;this.y=y;this.vx=vx;this.vy=vy;this.dmg=dmg;fromPlayer=fp;col=c;
    life=fp?85:72; dead=false;
  }
  void update(){ x+=vx;y+=vy;if(--life<=0||x<0||x>WW||y<0||y>WH) dead=true; }
  void draw(){
    // Glow layer
    stroke(red(col),green(col),blue(col),70);
    strokeWeight(fromPlayer?7:5.5f);
    line(x,y,x-vx*0.6f,y-vy*0.6f);
    // Core
    stroke(col); strokeWeight(fromPlayer?3:2.5f);
    line(x,y,x-vx*0.4f,y-vy*0.4f);
  }
}

// ─────────────────────────────────────────────────────────────
//  ██ GRENADE
// ─────────────────────────────────────────────────────────────
class Grenade {
  float x, y, vx, vy;
  int timer, maxTimer;
  boolean exploded=false;
  float r=6;

  Grenade(float sx, float sy, float tx, float ty) {
    x=sx; y=sy;
    float d=dist(sx,sy,tx,ty);
    float spd=min(d/30f,12f);
    float a=atan2(ty-sy,tx-sx);
    vx=cos(a)*spd; vy=sin(a)*spd;
    timer=maxTimer=70;
  }

  void update() {
    x+=vx; y+=vy;
    vx*=0.94f; vy*=0.94f;
    // Bounce off buildings
    for (Building b : buildings) {
      if (x>b.x&&x<b.x+b.w&&y>b.y&&y<b.y+b.h) { vx=-vx*0.6f; vy=-vy*0.6f; }
    }
    if (--timer<=0) explode();
  }

  void explode() {
    exploded=true;
    addShake(12);
    // Damage enemies in radius
    for (Enemy e : enemies) {
      float d=dist(x,y,e.x,e.y);
      if (d<90) { int dmg=(int)(80*(1-d/90f)); e.hit(dmg); }
    }
    // Big VFX
    for (int i=0;i<50;i++) {
      float a=random(TWO_PI), s=random(2,9);
      color c=(i%3==0)?color(255,200,50):(i%3==1)?color(255,100,20):color(180,180,180);
      vfx.add(new Spark(x,y,cos(a)*s,sin(a)*s,c,random(5,14),0.025f,true));
    }
    // Shockwave ring
    vfx.add(new Ring(x,y,90));
    // Crater decal
    decals.add(new Decal(x,y,1,40));
    // Screen text
    addFloatingText(x,y-40,"BOOM!",color(255,160,40),50);
  }

  void draw() {
    // Blink when close to explosion
    if (timer<25 && (timer/3)%2==0) {
      noStroke(); fill(255,80,40,180);
      ellipse(x,y,r*3,r*3);
    }
    // Grenade body
    fill(60,70,60); stroke(80,100,80); strokeWeight(1);
    ellipse(x,y,r*2,r*2);
    // Pin groove
    fill(100,120,100); noStroke();
    ellipse(x,y,r,r);
    // Danger ring
    float timerPct=(float)timer/maxTimer;
    stroke(lerp(255,100,timerPct),lerp(40,255,timerPct),40,180);
    strokeWeight(1.5f); noFill();
    ellipse(x,y,r*2+6,r*2+6);
  }
}

// ─────────────────────────────────────────────────────────────
//  ██ BUILDING
// ─────────────────────────────────────────────────────────────
class Building {
  float x, y, w, h;
  int style;
  color roofCol, wallCol, windowCol, accentCol;
  boolean hasAC, hasTank, hasHelipad;

  Building(float x,float y,float w,float h,int s){
    this.x=x;this.y=y;this.w=w;this.h=h;style=s;
    int[][] pal={
      {55,55,65, 38,38,48, 150,170,200, 70,80,120},  // concrete
      {100,70,55,75,50,38, 200,170,120, 130,90,70},   // brick
      {45,70,58, 30,52,42, 100,200,150, 60,100,80},   // glass-green
      {70,55,100,50,38,75, 170,140,220, 90,70,140},   // glass-purple
      {80,65,45, 55,45,28, 210,190,140, 110,90,60}    // sandy
    };
    int i=s%pal.length;
    roofCol=color(pal[i][0],pal[i][1],pal[i][2]);
    wallCol=color(pal[i][3],pal[i][4],pal[i][5]);
    windowCol=color(pal[i][6],pal[i][7],pal[i][8]);
    accentCol=color(pal[i][9],pal[i][10],pal[i][11]);
    hasAC    = (random(1)<0.5f);
    hasTank  = (random(1)<0.2f);
    hasHelipad=(w>80&&h>80&&random(1)<0.15f);
  }

  void draw() {
    // Wall shadow (south+east edge = pseudo-3D top-down)
    noStroke(); fill(0,0,0,70);
    rect(x+5,y+5,w,h,2);

    // Roof
    fill(roofCol); stroke(wallCol); strokeWeight(3);
    rect(x,y,w,h,2);

    // Roof detail: inner border
    stroke(accentCol,120); strokeWeight(1.5f); noFill();
    rect(x+5,y+5,w-10,h-10,1);

    // Stripe detail on some roofs
    if (style%2==0) {
      stroke(lerpColor(roofCol,color(255),0.1f),80); strokeWeight(1);
      for (float lx=x+8;lx<x+w-8;lx+=12) line(lx,y+5,lx,y+h-5);
    }

    // Helipad
    if (hasHelipad) {
      float hx=x+w/2, hy=y+h/2;
      noStroke(); fill(accentCol,80);
      ellipse(hx,hy,min(w,h)*0.7f,min(w,h)*0.7f);
      stroke(accentCol,160); strokeWeight(2); noFill();
      ellipse(hx,hy,min(w,h)*0.7f,min(w,h)*0.7f);
      stroke(accentCol,200); strokeWeight(3);
      line(hx-12,hy,hx+12,hy); line(hx,hy-12,hx,hy+12);
      // H letter
      fill(accentCol,200); noStroke(); textSize(16); textAlign(CENTER);
      text("H",hx,hy+6);
    }

    // AC unit
    if (hasAC) {
      float ax=x+random(10,w-20), ay=y+random(10,h-20);
      fill(70,80,90); noStroke();
      rect(ax,ay,16,10,1);
      fill(90,100,115); rect(ax+2,ay+2,12,4,1);
    }
    // Water tank
    if (hasTank) {
      float tx2=x+w-22, ty2=y+12;
      fill(90,75,60); stroke(70,55,42); strokeWeight(1);
      rect(tx2,ty2,16,16,3);
      fill(75,60,48); noStroke();
      rect(tx2+3,ty2+10,10,8);
    }

    // Windows grid
    noStroke();
    int cols=max(1,(int)(w/26));
    int rows=max(1,(int)(h/26));
    for (int c=1;c<=cols;c++) {
      for (int r2=1;r2<=rows;r2++) {
        float wx2=x+w*c/(cols+1);
        float wy2=y+h*r2/(rows+1);
        float ww2=w/(cols+1)*0.55f, wh=h/(rows+1)*0.55f;
        // Occasional lit window
        boolean lit=(sin(wx2*7.3f+wy2*4.1f)>0.4f);
        fill(lit?color(windowCol):color(red(windowCol)/3,green(windowCol)/3,blue(windowCol)/3), lit?160:80);
        rect(wx2-ww2/2,wy2-wh/2,ww2,wh,1);
        if(lit){ fill(red(windowCol),green(windowCol),blue(windowCol),30); rect(wx2-ww2/2,wy2-wh/2,ww2,wh,1); }
      }
    }
  }
}

// ─────────────────────────────────────────────────────────────
//  ██ PICKUP
// ─────────────────────────────────────────────────────────────
class Pickup {
  float x, y, bob;
  int type, life=600;
  // 0=hp, 1=ammo, 2=armor, 3=grenade

  color[] cols={color(60,220,90),color(80,160,255),color(100,200,255),color(255,160,40)};
  String[] labels={"HP","AMO","ARM","GRN"};
  String[] icons={"+"," B"," A","*"};

  Pickup(float x,float y,int t){ this.x=x;this.y=y;type=t;bob=random(TWO_PI); }

  void update(){ bob+=0.07f; life--; }

  void apply(Player p){
    if      (type==0){ p.hp=min(p.hp+50,p.maxHp); addFloatingText(x,y-20,"+50 HP",color(60,220,90),60); }
    else if (type==1){ for(Weapon w:p.weapons) w.ammo=min(w.ammo+w.maxMag*3,w.maxMag*8); addFloatingText(x,y-20,"AMMO",color(80,160,255),60); }
    else if (type==2){ p.armor=min(p.armor+40,p.maxArmor); addFloatingText(x,y-20,"+ARMOR",color(100,200,255),60); }
    else if (type==3){ p.grenades=min(p.grenades+2,8); addFloatingText(x,y-20,"+2 GRENADES",color(255,160,40),60); }
    for(int i=0;i<16;i++){
      float a=random(TWO_PI),s=random(2,5);
      vfx.add(new Spark(x,y,cos(a)*s,sin(a)*s,cols[type],4,0.06f));
    }
  }

  void drawGlow(){
    float fade=(life<60)?(float)life/60f:1f;
    noStroke(); fill(red(cols[type]),green(cols[type]),blue(cols[type]),50*fade);
    ellipse(x,y+sin(bob)*3,38,38);
  }

  void draw(){
    float by2=y+sin(bob)*3;
    float fade=(life<60)?(float)life/60f:1f;
    // Spinning ring
    noFill();
    stroke(cols[type],140*fade); strokeWeight(1.5f);
    float ra=frameCount*0.05f;
    pushMatrix(); translate(x,by2); rotate(ra);
    rect(-10,-10,20,20,3);
    popMatrix();
    // Core
    fill(lerpColor(cols[type],color(255),0.3f)); stroke(cols[type]); strokeWeight(1.5f);
    ellipse(x,by2,18,18);
    // Icon
    fill(255,255,255,220*fade); noStroke();
    textSize(9); textAlign(CENTER);
    text(labels[type],x,by2+3);
  }
}

// ─────────────────────────────────────────────────────────────
//  ██ DECAL
// ─────────────────────────────────────────────────────────────
class Decal {
  float x, y, r;
  int type; // 0=blood, 1=crater, 2=bullet hole
  float a=1;

  Decal(float x,float y,int t,float r){ this.x=x;this.y=y;type=t;this.r=r; }

  void draw(){
    noStroke();
    if(type==0){ fill(90,8,8,a*180); ellipse(x,y,r*2,r*2); }
    else if(type==1){
      fill(25,22,20,a*200); ellipse(x,y,r*2,r*2);
      fill(40,35,30,a*140); ellipse(x,y,r*1.2f,r*1.2f);
      stroke(60,50,40,a*100); strokeWeight(1); noFill();
      for(int i=0;i<6;i++){
        float ba=i*TWO_PI/6+random(0.3f);
        line(x,y,x+cos(ba)*r*1.4f,y+sin(ba)*r*1.4f);
      }
    } else {
      fill(20,20,25,a*200); ellipse(x,y,r*2,r*2);
      fill(35,35,40,a*150); ellipse(x,y,r,r);
    }
  }
}

// ─────────────────────────────────────────────────────────────
//  ██ VFX SYSTEM
// ─────────────────────────────────────────────────────────────
abstract class VFXLayer {
  boolean above=false;
  abstract void update();
  abstract boolean dead();
  abstract void draw();
}

class Spark extends VFXLayer {
  float x,y,vx,vy,life,decay,size;
  color col;
  Spark(float x,float y,float vx,float vy,color c,float sz,float d){ this(x,y,vx,vy,c,sz,d,false); }
  Spark(float x,float y,float vx,float vy,color c,float sz,float d,boolean ab){
    this.x=x;this.y=y;this.vx=vx;this.vy=vy;col=c;size=sz;decay=d;life=1;above=ab;
  }
  void update(){ x+=vx;y+=vy;vx*=0.92f;vy*=0.92f;life-=decay; }
  boolean dead(){ return life<=0; }
  void draw(){
    noStroke();
    fill(red(col),green(col),blue(col),life*200);
    ellipse(x,y,size*life*2,size*life*2);
    // Bright core
    fill(255,255,255,life*100);
    ellipse(x,y,size*life*0.7f,size*life*0.7f);
  }
}

class Ring extends VFXLayer {
  float x,y,maxR,curR,life;
  Ring(float x,float y,float mr){ this.x=x;this.y=y;maxR=mr;curR=0;life=1;above=true; }
  void update(){ curR+=maxR*0.08f;life-=0.07f; }
  boolean dead(){ return life<=0; }
  void draw(){
    noFill();
    stroke(255,200,80,life*200);
    strokeWeight(life*4);
    ellipse(x,y,curR*2,curR*2);
    stroke(255,255,255,life*80);
    strokeWeight(1);
    ellipse(x,y,curR*1.8f*2,curR*1.8f*2);
  }
}

class FloatText extends VFXLayer {
  float x,y;
  String txt;
  color col;
  int life, maxLife;
  FloatText(float x,float y,String t,color c,int l){
    this.x=x;this.y=y;txt=t;col=c;life=maxLife=l;above=true;
  }
  void update(){ y-=0.6f;life--; }
  boolean dead(){ return life<=0; }
  void draw(){
    float a=(float)life/maxLife;
    fill(red(col),green(col),blue(col),a*240);
    textFont(fontBig); textSize(16); textAlign(CENTER);
    text(txt,x,y);
  }
}
