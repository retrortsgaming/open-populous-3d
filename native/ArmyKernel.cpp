// The army's inner loop for Open Populous 3D. Same rules, same order and the
// same number formats as combat.gd / main.gd, so a battle plays out bit for
// bit as it does in script. It works directly on the live unit dictionaries:
// a row keeps the addresses of a unit's fields, never a copy of its state.
// Anything rare (a blow landing, a new route, a hero, a worker, magic) is
// still decided by the script, called at the same point of the roster.
// With this library missing the game simply runs the script path.
//
// If you change combat.gd advance/targets/find_unit/pass_step/separate or
// main.gd step_unit/place_unit, change it here too.
#include "gdextension_interface.h"
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <unordered_map>
#include <vector>
#ifdef _WIN32
#define OPEN_CALL extern "C" __declspec(dllexport)
#else
#define OPEN_CALL extern "C" __attribute__((visibility("default")))
#endif
int coresAsk(int mode);int coresHere();   // Cores.cpp

namespace army {
using I=int64_t;
using Ref=GDExtensionConstTypePtr;
enum : int { NIL=0,BOOL=1,INT=2,FLOAT=3,STRING=4,VECTOR2=5 };
static const int T_ARRAY=GDEXTENSION_VARIANT_TYPE_ARRAY,T_DICT=GDEXTENSION_VARIANT_TYPE_DICTIONARY,
    T_OBJECT=GDEXTENSION_VARIANT_TYPE_OBJECT,T_NAME=GDEXTENSION_VARIANT_TYPE_STRING_NAME,
    T_V2S=GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY,T_F32=GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY,
    T_V3S=GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY,T_INKS=GDEXTENSION_VARIANT_TYPE_PACKED_COLOR_ARRAY;
struct V2 {float x,y;};
struct V3 {float x,y,z;};
struct Pose {float m[12];};
struct Cell {int32_t x,y;};
// Godot's Variant on a 64-bit single precision build. Checked at start-up.
struct Var {
    int32_t type=0; int32_t pad=0;
    union {double f; I i; bool b; V2 v; void* ptr; uint64_t raw[2]={0,0};};
};
static_assert(sizeof(Var)==24 && sizeof(Pose)==48,"Variant layout");

#define API(X) \
    X(ClassdbRegisterExtensionClass6,addClass,"classdb_register_extension_class6") \
    X(ClassdbUnregisterExtensionClass,removeClass,"classdb_unregister_extension_class") \
    X(ClassdbRegisterExtensionClassMethod,addMethod,"classdb_register_extension_class_method") \
    X(ClassdbConstructObject3,construct,"classdb_construct_object3") \
    X(ObjectSetInstance,setInstance,"object_set_instance") \
    X(StringNameNewWithLatin1Chars,makeName,"string_name_new_with_latin1_chars") \
    X(StringNewWithLatin1Chars,makeString,"string_new_with_latin1_chars") \
    X(StringToLatin1Chars,latin,"string_to_latin1_chars") \
    X(VariantNewCopy,copyVar,"variant_new_copy") \
    X(VariantDestroy,freeVar,"variant_destroy") \
    X(VariantCall,callVar,"variant_call") \
    X(VariantGetNamed,getNamed,"variant_get_named") \
    X(VariantSetNamed,setNamed,"variant_set_named") \
    X(GetVariantFromTypeConstructor,fromType,"get_variant_from_type_constructor") \
    X(GetVariantToTypeConstructor,toType,"get_variant_to_type_constructor") \
    X(VariantGetPtrBuiltinMethod,builtin,"variant_get_ptr_builtin_method") \
    X(VariantGetPtrUtilityFunction,utility,"variant_get_ptr_utility_function") \
    X(VariantGetPtrDestructor,destructor,"variant_get_ptr_destructor") \
    X(VariantGetPtrConstructor,constructor,"variant_get_ptr_constructor") \
    X(ArrayOperatorIndexConst,arrayAt,"array_operator_index_const") \
    X(DictionaryOperatorIndex,dictPut,"dictionary_operator_index") \
    X(DictionaryOperatorIndexConst,dictAt,"dictionary_operator_index_const") \
    X(PackedVector2ArrayOperatorIndex,v2Put,"packed_vector2_array_operator_index") \
    X(PackedVector2ArrayOperatorIndexConst,v2At,"packed_vector2_array_operator_index_const") \
    X(PackedVector3ArrayOperatorIndex,v3Put,"packed_vector3_array_operator_index") \
    X(PackedFloat32ArrayOperatorIndex,f32Put,"packed_float32_array_operator_index") \
    X(PackedFloat32ArrayOperatorIndexConst,f32At,"packed_float32_array_operator_index_const") \
    X(PackedInt32ArrayOperatorIndexConst,i32At,"packed_int32_array_operator_index_const") \
    X(PackedColorArrayOperatorIndex,inkPut,"packed_color_array_operator_index") \
    X(ClassdbGetMethodBind,bindOf,"classdb_get_method_bind") \
    X(ObjectMethodBindPtrcall,ptrcall,"object_method_bind_ptrcall")
#define DECLARE(type,name,label) static GDExtensionInterface##type name;
API(DECLARE)
static GDExtensionInterfaceGetVariantGetInternalPtrFunc internalOf;
static GDExtensionInterfaceObjectGetInstanceFromId byInstance;
static GDExtensionClassLibraryPtr library;
static GDExtensionPtrDestructor dropName,dropString;
static GDExtensionPtrBuiltInMethod dictSize,dictHas,arraySize,v2Size,v3Size,f32Size,i32Size,inkSize,mAngle,mAngleTo,mTurn;
static GDExtensionPtrUtilityFunction uSin,uCos,uDiff,uRotate,uAtan2,uAsin;
static GDExtensionMethodBindPtr bSolid,bInside,bSetPose,bGetPose,bAnim,bPlay,bRate,bScale,bAt,bLength,bSeek,bHas;
static GDExtensionVariantFromTypeConstructorFunc nameVar,stringVar;
static GDExtensionTypeFromVariantConstructorFunc objectOf;
static bool usable=false;

struct Name {uintptr_t d=0;const char* text=nullptr; void set(const char* s){makeName(&d,s,false);text=s;} };
static void* body(Var* v){return &v->raw[0];}
static Var none(){Var v;std::memset(&v,0,sizeof v);return v;}
static Var fvar(double x){Var v=none();v.type=FLOAT;v.f=x;return v;}
static Var ivar(I x){Var v=none();v.type=INT;v.i=x;return v;}
static Var v2var(V2 x){Var v=none();v.type=VECTOR2;v.v=x;return v;}
static bool plain(int t){return t<=FLOAT || t==VECTOR2;}
static void clear(Var& v){if(!plain(v.type))freeVar(&v);v=none();}
static double num(const Var* v){return v->type==FLOAT?v->f:v->type==INT?double(v->i):v->type==BOOL?double(v->b):0.;}
static I whole(const Var* v){return v->type==INT?v->i:v->type==FLOAT?I(v->f):v->type==BOOL?I(v->b):0;}
static bool truth(const Var* v){
    switch(v->type){case NIL:return false;case BOOL:return v->b;case INT:return v->i!=0;case FLOAT:return v->f!=0;default:return true;}
}
static void putF(Var* v,double x){if(!plain(v->type))freeVar(v);v->type=FLOAT;v->f=x;}
static void putI(Var* v,I x){if(!plain(v->type))freeVar(v);v->type=INT;v->i=x;}
static void putB(Var* v,bool x){if(!plain(v->type))freeVar(v);v->type=BOOL;v->raw[0]=0;v->b=x;}
static void putV(Var* v,V2 x){if(!plain(v->type))freeVar(v);v->type=VECTOR2;v->v=x;}

// ---- the engine's own arithmetic. Vector2 is 32-bit, a script number 64-bit.
static V2 operator+(V2 a,V2 b){return {a.x+b.x,a.y+b.y};}
static V2 operator-(V2 a,V2 b){return {a.x-b.x,a.y-b.y};}
static V2 mul(V2 a,double k){float f=float(k);return {a.x*f,a.y*f};}
static bool same(V2 a,V2 b){return a.x==b.x && a.y==b.y;}
static double len2(V2 a){return a.x*a.x+a.y*a.y;}
static double len(V2 a){return std::sqrt(a.x*a.x+a.y*a.y);}
static double dist2(V2 a,V2 b){return (a.x-b.x)*(a.x-b.x)+(a.y-b.y)*(a.y-b.y);}
static double dist(V2 a,V2 b){return std::sqrt((a.x-b.x)*(a.x-b.x)+(a.y-b.y)*(a.y-b.y));}
static double dot(V2 a,V2 b){return a.x*b.x+a.y*b.y;}
static V2 unit(V2 a){float l=a.x*a.x+a.y*a.y;if(l!=0){l=std::sqrt(l);a.x/=l;a.y/=l;}return a;}
static V2 mix(V2 a,V2 b,double t){float w=float(t);return {a.x+(b.x-a.x)*w,a.y+(b.y-a.y)*w};}
static V2 toward(V2 a,V2 b,double d){
    float delta=float(d);V2 vd=b-a;float l=std::sqrt(vd.x*vd.x+vd.y*vd.y);
    if(l<=delta || l<0.00001f)return b;
    return {a.x+vd.x/l*delta,a.y+vd.y/l*delta};
}
static double toward1(double a,double b,double d){return std::abs(b-a)<=d?b:a+(b-a>0?1.:b-a<0?-1.:0.)*d;}
static double step01(double a,double b,double x){double s=std::clamp((x-a)/(b-a),0.,1.);return s*s*(3.-2.*s);}
static double lerp1(double a,double b,double t){return a+(b-a)*t;}
static int ifloor(double x){return int(std::floor(x));}
static double fn(GDExtensionPtrUtilityFunction f,double a){double r=0;Ref in[]={&a};f(&r,in,1);return r;}
static double fn(GDExtensionPtrUtilityFunction f,double a,double b){double r=0;Ref in[]={&a,&b};f(&r,in,2);return r;}
static double fn(GDExtensionPtrUtilityFunction f,double a,double b,double c){double r=0;Ref in[]={&a,&b,&c};f(&r,in,3);return r;}
static double angle(V2 a){double r=0;mAngle(&a,nullptr,&r,0);return r;}
static double angleTo(V2 a,V2 b){double r=0;Ref in[]={&b};mAngleTo(&a,in,&r,1);return r;}
constexpr double PI=3.14159265358979323846;

// ---- one unit
#define FIELDS(X) X(hp)X(p)X(yaw)X(cd)X(cast)X(delay)X(stun)X(flash)X(reveal)X(rally)X(clean)X(panic)X(ship)X(garrison) \
    X(air)X(debark)X(ragdoll)X(drown)X(home_phase)X(id)X(team)X(hero)X(role)X(rev)X(order)X(index)X(route)X(speed)X(moving) \
    X(target)X(action_type)X(foe)X(foe_type)X(pin)X(timer)X(chase)X(auto_chase)X(leash)X(transport)X(reserved_watch)X(veil) \
    X(attack_style)X(punch_step)X(raid)X(flight_height)X(node)X(anim)X(chain)X(trance)
#define EXTRAS(X) X(front)X(egress)X(mustered)X(last_step)X(untouchable)X(kneel)X(swing)X(home_team)X(max)X(ward)
enum Word : uint8_t {W_NONE,W_OTHER,GUARDIAN,SLINGER,MENDER,NAVIGATOR,HAND,ECHO,ARCHER,UNIT,TURNCOAT};
struct Row {
    Var hold;             // keeps the dictionary alive while its addresses are in use
    void* key=nullptr;    // the shared dictionary body
    I size=-1,ident=0;
    bool whole=false;     // every expected field is there
    bool drill=false;     // an ordinary fighter by birth
    int seat=-1;          // row in the drawn crowd's table
    bool fresh=false;     // moved since that row was written
    int at=-1;            // roster position in this tick
    Word job=W_NONE;
#define MEMBER(n) Var* n=nullptr;
    FIELDS(MEMBER) EXTRAS(MEMBER)
    void *node_=nullptr,*anim_=nullptr;
    uint64_t nodeRaw=0,animRaw=0;
    Pose was{},now{},shown{};
    V2 stand{}; double standYaw=0,standGround=0,standLift=0;
    I placed=-1; double span=1; bool posed=false,glide=false;
    double seen=-1; int plant=-1;
    double bar[4]={0,0,0,0}; bool barred=false;   // health shown, slow tail, last hurt, last drawn
};
#define KEYVAR(n) static Var k_##n;
FIELDS(KEYVAR) EXTRAS(KEYVAR)
static Var k_fire,s_unit;
static Name n_running,n_empty;
static std::unordered_map<void*,Row*> rows;
static std::unordered_map<I,Row*> byId;
static std::unordered_map<void*,Word> words;
static std::vector<Var> wordHold;
static std::vector<Row*> live;
static std::vector<V2> crowd;
static std::vector<float> land;
static Var combat,game,world,mixer,unitsVar,climateVar;
static void* nav=nullptr;
static double R=256./(2.*PI);
static bool expedition=true,indexed=false,hasEcho=false,inStep=false,snow=false;
static I hearing=0;
static bool byHand=false;
static I revision=0,tick=0,displaced=-1;
static double mixClock=0;
static double reachGuardian=.348,reachSlinger=6.2;
static I calls=0,natives=0,scripts=0;

struct Names {Name units,revision,displaced_tick,tick_count,hostile,clock,state;} ns;
#define CALLS(X) X(monitor_targets)X(target_mark)X(pick_other)X(stop_attack)X(disengage)X(monitor_approach)X(monitor_strike)X(monitor_start) \
    X(kernel_step)X(kernel_shore)X(kernel_route)X(kernel_run)X(kernel_steer)X(kernel_guard)X(kernel_idle)X(kernel_sway)X(kernel_pray)X(kernel_print)X(foot_down)X(foot)X(facing)
#define CALLNAME(n) static Name c_##n;
CALLS(CALLNAME)

static Word read(const Var* v){
    if(v->type!=STRING && v->type!=T_NAME)return W_NONE;
    if(!v->ptr)return W_NONE;
    auto it=words.find(v->ptr);
    if(it!=words.end())return it->second;
    char text[24]{};
    Var s=none();
    if(v->type==STRING)latin(&v->raw[0],text,23);
    else {
        static GDExtensionPtrConstructor make=constructor(GDEXTENSION_VARIANT_TYPE_STRING,2);
        uintptr_t str=0;Ref in[]={&v->raw[0]};make(&str,in);latin(&str,text,23);dropString(&str);
    }
    Word w=W_OTHER;
    struct {const char* n;Word w;} all[]={{"guardian",GUARDIAN},{"slinger",SLINGER},{"mender",MENDER},{"navigator",NAVIGATOR},{"hand",HAND},{"echo",ECHO},{"archer",ARCHER},{"unit",UNIT},{"turncoat",TURNCOAT},{"",W_NONE}};
    for(auto& a:all)if(!std::strcmp(a.n,text))w=a.w;
    // Hold the text, so its address can never come back with another word.
    copyVar(&s,v);wordHold.push_back(s);words[v->ptr]=w;
    return w;
}
static void* objectIn(const Var* v){void* o=nullptr;if(v->type==T_OBJECT)objectOf(&o,const_cast<Var*>(v));return o;}
static I sizeOf(GDExtensionPtrBuiltInMethod f,const void* at){I n=0;f(const_cast<void*>(at),nullptr,&n,0);return n;}
static bool has(void* dict,const Var& key){GDExtensionBool r=0;Ref in[]={&key};dictHas(dict,in,&r,1);return r!=0;}
static Var* find(void* dict,const Var& key){return has(dict,key)?static_cast<Var*>(dictAt(dict,&key)):nullptr;}

static void attach(Row* r){
    void* d=body(&r->hold);
    r->size=sizeOf(dictSize,d);
    r->whole=true;
#define SEEK(n) r->n=find(d,k_##n);if(!r->n)r->whole=false;
#define MAYBE(n) r->n=find(d,k_##n);
    FIELDS(SEEK) EXTRAS(MAYBE)
    if(!r->whole)return;
    r->ident=whole(r->id);
    r->job=read(r->role);
    r->drill=(r->job==GUARDIAN || r->job==SLINGER || r->job==HAND) && !truth(r->hero);
    r->nodeRaw=0;
    byId[r->ident]=r;
}
static Row* rowOf(const Var* v){
    if(v->type!=T_DICT)return nullptr;
    auto it=rows.find(v->ptr);
    if(it!=rows.end()){
        Row* r=it->second;
        if(sizeOf(dictSize,body(&r->hold))!=r->size)attach(r);
        return r;
    }
    Row* r=new Row();
    copyVar(&r->hold,v);r->key=v->ptr;
    attach(r);
    rows[r->key]=r;
    return r;
}
static void release(Row* r){
    auto it=byId.find(r->ident);
    if(it!=byId.end() && it->second==r)byId.erase(it);
    freeVar(&r->hold);delete r;
}
static void wipeGrid();
static Var navVar;   // keeps the ground grid alive as long as nav is used
static void forget(){
    wipeGrid();
    for(auto& p:rows)release(p.second);
    rows.clear();byId.clear();live.clear();crowd.clear();
    for(auto& v:wordHold)freeVar(&v);
    wordHold.clear();words.clear();
    for(Var* v:{&combat,&game,&world,&mixer,&unitsVar,&climateVar,&navVar})clear(*v);
    nav=nullptr;land.clear();inStep=false;
}

// Test runs with OP3D_ARMY_AUDIT=1 compare every cached address with what the
// engine says now. A line here is a pointer that would have been used stale.
static bool auditing=false;
static I audits=0,stale=0;
static void audit(const char* where){
    if(!auditing)return;
    audits++;
    for(Row* r:live){
        if(!r)continue;
        void* d=body(&r->hold);
        if(sizeOf(dictSize,d)!=r->size && std::strcmp(where,"glide"))continue;   // attach() comes before the next use of this row
        auto wrong=[&](const char* n,const void* had,const void* is){
            if(had==is)return;
            if(++stale<=200){std::fprintf(stdout,"ARMY_STALE %s field %s unit %lld had %p is %p tick %lld\n",where,n,(long long)r->ident,had,is,(long long)0);std::fflush(stdout);}
        };
#define SAME(n) wrong(#n,r->n,find(d,k_##n));
        FIELDS(SAME) EXTRAS(SAME)
        if(r->whole && r->node_ && r->nodeRaw==r->node->raw[0]){
            wrong("node object",r->node_,byInstance(r->nodeRaw));
            if(r->anim_)wrong("anim object",r->anim_,byInstance(r->anim->raw[0]));
        }
    }
    if(audits%2000==0){std::fprintf(stdout,"ARMY_AUDIT passes %lld stale %lld\n",(long long)audits,(long long)stale);std::fflush(stdout);}
}

// ---- the grid of the ground
static Var member(Var& of,Name& n){Var v=none();GDExtensionBool ok=0;getNamed(&of,&n.d,&v,&ok);return v;}
static double altitude(V2 p){
    if(land.size()<512*256)return 0;
    float ax=p.x*2.f,ay=p.y*2.f;
    int x=ifloor(ax),y=ifloor(ay);
    double fx=double(ax)-x,fy=double(ay)-y;
    int left=(x+256)&511,right=(x+257)&511;
    int top=std::clamp(y+128,0,255)*512,bottom=std::clamp(y+129,0,255)*512;
    double a=lerp1(land[top+left],land[top+right],fx),b=lerp1(land[bottom+left],land[bottom+right],fx);
    return lerp1(a,b,fy);
}
static bool passable(V2 p){
    V2 q=mul(p,2);
    Cell c{int(std::round(q.x)),int(std::round(q.y))};
    GDExtensionBool in=0,solid=0;Ref args[]={&c};
    ptrcall(bInside,nav,args,&in);
    if(!in)return false;
    ptrcall(bSolid,nav,args,&solid);
    return !solid;
}

// ---- who stands where. Bucket k holds the roster indices, in order, whose
// position rounds to within one cell of it, as in crowd_snapshot().
constexpr double CS=.545;
struct Bucket {std::vector<int> at;int stamp=0;};
static std::unordered_map<uint64_t,Bucket> cells;
static int stamp=0;
static const std::vector<int> nobody;
static void wipeGrid(){cells.clear();indexed=hasEcho=false;}
static uint64_t key(int x,int y){return uint64_t(uint32_t(x))<<32|uint32_t(y);}
static std::vector<int>& bucket(int x,int y){
    Bucket& b=cells[key(x,y)];
    if(b.stamp!=stamp){b.at.clear();b.stamp=stamp;}
    return b.at;
}
static const std::vector<int>& peek(int x,int y){
    auto it=cells.find(key(x,y));
    return it==cells.end() || it->second.stamp!=stamp?nobody:it->second.at;
}
static void plot(V2 p,int i){
    int x=ifloor(p.x*CS),y=ifloor(p.y*CS);
    for(int k=0;k<4;k++)bucket(x+(k&1),y+(k>>1)).push_back(i);
}
static void moved(int i,V2 p){
    if(size_t(i)>=crowd.size())return;
    V2 q=crowd[i];
    if(same(p,q))return;
    int x=ifloor(q.x*CS),y=ifloor(q.y*CS),nx=ifloor(p.x*CS),ny=ifloor(p.y*CS);
    if(x!=nx || y!=ny){
        for(int k=0;k<4;k++){auto& b=bucket(x+(k&1),y+(k>>1));auto it=std::lower_bound(b.begin(),b.end(),i);if(it!=b.end() && *it==i)b.erase(it);}
        for(int k=0;k<4;k++){auto& b=bucket(nx+(k&1),ny+(k>>1));b.insert(std::lower_bound(b.begin(),b.end(),i),i);}
    }
    crowd[i]=p;
}
static const std::vector<int>& around(V2 p){return peek(ifloor(p.x*CS+.5),ifloor(p.y*CS+.5));}

// The live roster, read again after every call into the script.
static void roster(){
    void* a=body(&unitsVar);
    I n=sizeOf(arraySize,a);
    size_t old=live.size();
    live.resize(size_t(n));
    if(!n)return;
    const Var* v=static_cast<const Var*>(arrayAt(a,0));
    for(I i=0;i<n;i++)if(size_t(i)>=old || !live[i] || live[i]->key!=v[i].ptr)live[i]=rowOf(v+i);
}
static void refresh(){
    Var u=member(game,ns.units);
    if(u.type==T_ARRAY && u.ptr!=unitsVar.ptr){clear(unitsVar);unitsVar=u;}else clear(u);
    roster();
    Var a=member(world,ns.revision);revision=whole(&a);
    Var b=member(combat,ns.displaced_tick);displaced=whole(&b);
    static unsigned turn=0;if(auditing && inStep && ++turn%16==0)audit("step");
}
// Test runs can price every call into the script: cost(name).
struct Price {double us=0;I n=0;};
static std::unordered_map<uintptr_t,Price> prices;
static bool pricing=false;
static double micros(){return std::chrono::duration<double,std::micro>(std::chrono::steady_clock::now().time_since_epoch()).count();}
static I turnOf=0;   // the fighter whose turn it is
static Var ask(Var& who,Name& what,std::initializer_list<const Var*> args){
    const double began=pricing?micros():0;
    const GDExtensionConstVariantPtr* in=reinterpret_cast<const GDExtensionConstVariantPtr*>(args.begin());
    Var r=none();GDExtensionCallError e{};
    callVar(&who,&what.d,in,I(args.size()),&r,&e);
    calls++;
    if(pricing){auto& p=prices[what.d];p.us+=micros()-began;p.n++;}
    return r;
}
static void tell(Name& what,std::initializer_list<const Var*> args){Var r=ask(combat,what,args);clear(r);if(inStep)refresh();}

// ---- choosing an opponent
static double reachOf(Row* u){return u->job==GUARDIAN?reachGuardian:u->job==SLINGER?reachSlinger:u->job==NAVIGATOR?5.1:u->job==MENDER?4.65:0.;}
static bool on(const Var* v){return v && truth(v);}
static bool hidden(Row* o,double d){return on(o->untouchable) || (truth(o->veil) && d>2.1025);}
static bool absent(Row* o){return truth(o->ship) || truth(o->garrison) || truth(o->home_phase) || num(o->hp)<=0 || num(o->drown)>0;}
// The alliance of every row, tribes.gd side. Two rows with the same number are
// friends. A match for several tribes has one speed for all.
static I sides[4]={0,1,2,3};
static bool together=false;
static I kin(I t){return t>=0 && t<4?sides[t]:t;}
static I gridFoe(V2 p,I team,bool raid,double range2){
    double sx=p.x*CS,sy=p.y*CS;
    int cx=ifloor(sx+.5),cy=ifloor(sy+.5);
    double fx=sx-cx,fy=sy-cy,edge=1.-std::max(std::abs(fx),std::abs(fy));
    int best=-1;double rank=INFINITY,bound=(range2+.001)*CS*CS;
    static const Cell ring[25]={{0,0},{-2,0},{0,-2},{0,2},{2,0},{-2,-2},{-2,2},{2,-2},{2,2},
        {-4,0},{0,-4},{0,4},{4,0},{-4,-2},{-4,2},{-2,-4},{-2,4},{2,-4},{2,4},{4,-2},{4,2},{-4,-4},{-4,4},{4,-4},{4,4}};
    static const int from[4]={0,1,9,25};
    for(int k=0;k<3;k++){
        for(int j=from[k];j<from[k+1];j++){
            double dx=std::max(0.,std::abs(fx-ring[j].x)-1.),dy=std::max(0.,std::abs(fy-ring[j].y)-1.);
            if(dx*dx+dy*dy>bound)continue;
            for(int i:peek(cx+ring[j].x,cy+ring[j].y)){
                if(size_t(i)>=crowd.size())continue;
                double d=dist2(p,crowd[i]);
                if(d>range2)continue;
                Row* o=live[i];
                if(!o || !o->whole || kin(team)==kin(whole(o->team)) || absent(o))continue;
                if(hidden(o,d))continue;
                if(o->job==MENDER)d*=.77;else if(o->job==HAND && !raid)d*=1.43;
                if(d<rank || (d==rank && i<best)){
                    best=i;rank=d;range2=std::min(range2,d/.77+.001);bound=(range2+.001)*CS*CS;
                }
            }
        }
        if(edge*edge>bound)break;
        edge+=2.;
    }
    return best<0?0:live[best]->ident;
}
static I findUnit(Row* u){
    if(u->job==HAND || u->job==ECHO || u->job==TURNCOAT)return 0;
    Word arm=read(u->attack_style);
    double radius=arm==GUARDIAN?4.95:reachOf(u);
    double range2=radius*radius;
    V2 p=u->p->v;I team=whole(u->team);bool raid=truth(u->raid);
    if(indexed && !hasEcho && radius*CS<4.49 && displaced!=tick && live.size()==crowd.size())return gridFoe(p,team,raid,range2);
    I best=0;double rank=INFINITY;
    for(Row* o:live){
        if(!o || !o->whole)continue;
        double d=dist2(p,o->p->v);
        if(d>range2 || kin(team)==kin(whole(o->team)) || absent(o))continue;
        if(hidden(o,d))continue;
        if(o->job==ECHO)return o->ident;
        if(o->job==MENDER)d*=.77;
        if(o->job==HAND && !raid)d*=1.43;
        if(d<rank){rank=d;best=o->ident;}
    }
    return best;
}
static Row* resolve(I id){
    if(!id)return nullptr;
    auto it=byId.find(id);
    if(it==byId.end())return nullptr;
    Row* o=it->second;
    return !o->whole || absent(o)?nullptr:o;
}
static bool closeEnough(Row* u,Row* o,double d){
    if(d>reachOf(u))return false;
    if(read(u->attack_style)!=GUARDIAN)return true;
    V2 a=u->p->v,b=o->p->v;
    return num(o->air)<=0 && altitude(mix(a,b,.4))>=.055 && std::abs(altitude(a)-altitude(b))<=.327;
}
static bool isUnit(const Var* kind){return read(kind)==UNIT;}
// monitor_targets for a duel between two people. Beasts, buildings, boats
// and explicit orders stay in the script. "other" reports that case.
static Row* targets(Row* u,double dt,bool& other,bool& chosen){
    other=chosen=false;
    if(u->job==HAND || truth(u->order) || num(u->stun)>0 || truth(u->transport) || truth(u->reserved_watch))return nullptr;
    if(num(u->air)>0 || num(u->debark)>0 || num(u->hp)<=0)return nullptr;
    bool busy=num(u->delay)>0 && num(u->target)>0;
    if(truth(u->pin) || (busy && !isUnit(u->action_type)) || (truth(u->foe) && !isUnit(u->foe_type))){other=true;return nullptr;}
    putF(u->timer,num(u->timer)-dt);
    putF(u->chase,num(u->chase)-dt);
    I team=whole(u->team);
    if(busy){
        Row* now=resolve(whole(u->target));
        if(now && kin(whole(now->team))!=kin(team))return now;
        tell(c_stop_attack,{&u->hold});
    }
    if(num(u->timer)<=0){
        I foe=findUnit(u);
        putI(u->foe,foe);
        if(!isUnit(u->foe_type)){freeVar(u->foe_type);copyVar(u->foe_type,&s_unit);}
        if(!foe)tell(c_pick_other,{&u->hold});
        putF(u->timer,.158+.011*(u->ident%6));
    }
    if(!truth(u->foe) && !truth(u->auto_chase))return nullptr;
    if(truth(u->foe) && !isUnit(u->foe_type)){
        // The search just settled on a building or an animal. The script
        // finishes this choice, the timers have already run.
        other=chosen=true;
        return nullptr;
    }
    Row* o=resolve(whole(u->foe));
    if(!o || kin(whole(o->team))==kin(team) || on(o->untouchable)){
        if(truth(u->auto_chase))tell(c_disengage,{&u->hold});
        return nullptr;
    }
    V2 a=u->p->v,b=o->p->v;
    double d=dist(a,b);
    if(d>1.45 && (truth(u->veil) || truth(o->veil)))return nullptr;
    if(truth(u->auto_chase) && (dist(b,u->leash->v)>5.75 || dist(a,u->leash->v)>6.)){
        putI(u->foe,0);putF(u->timer,1.2);
        tell(c_disengage,{&u->hold});
        return nullptr;
    }
    if(closeEnough(u,o,d))return o;
    if(num(u->chase)<=0 && read(u->attack_style)==GUARDIAN)tell(c_monitor_approach,{&u->hold,&o->hold,&s_unit});
    return nullptr;
}

// ---- walking
static bool clearPass(V2 a,V2 b){
    int n=int(std::ceil(dist(a,b)/.12));
    for(int k=1;k<=n;k++)if(!passable(mix(a,b,double(k)/n)))return false;
    return true;
}
// combat.gd keeps_dry: in a shared match nobody makes room by stepping into the sea.
static bool keepsDry(V2 from,V2 to){
    if(!together)return true;
    double low=altitude(to);
    return low>=-.016 || low>=altitude(from);
}
static void* road(Row* u){return internalOf(GDExtensionVariantType(T_V2S))(u->route);}
static I roadLen(Row* u){return u->route->type==T_V2S?sizeOf(v2Size,road(u)):0;}
// The point at i, or false when the route has none (any more).
static bool roadAt(Row* u,I i,V2& out){
    if(i<0 || i>=roadLen(u))return false;
    const void* p=v2At(road(u),i);
    if(p)out=*static_cast<const V2*>(p);
    return p!=nullptr;
}
static V2 passStep(Row* u,V2 step,double travel){
    V2 here=u->p->v,straight=toward(here,step,travel),v=step-here;
    if(len2(v)<.0049 || !inStep || crowd.size()!=live.size())return straight;
    V2 ahead=unit(v),across={ahead.y,-ahead.x};
    double nearest=.795,give=0;
    I foe=whole(u->foe);bool duel=foe && isUnit(u->foe_type);
    for(int i:around(here)){
        V2 delta=crowd[i]-here;
        if(len2(delta)>.83)continue;
        double d=dot(delta,ahead);
        if(d<=0 || d>=nearest)continue;
        double side=dot(delta,across);
        if(std::abs(side)>.412)continue;
        Row* o=live[i];
        if(!o || !o->whole || o==u || truth(o->moving) || num(o->hp)<=0 || truth(o->ship) || truth(o->garrison) || num(o->air)>0 || truth(o->ragdoll))continue;
        if(duel && foe==o->ident)continue;
        double clear=truth(u->hero) || truth(o->hero)?.392:.326;
        if(std::abs(side)>=clear)continue;
        V2 at=o->p->v;
        if(dist2(at,step)<clear*clear){
            I index=whole(u->index);
            V2 next;
            if(index<0 || !roadAt(u,index+1,next))continue;
            V2 offset=step-at,away=len2(offset)>.0001?unit(offset):across;
            V2 bend=at+mul(away,clear+.112);
            if(!clearPass(here,bend) || !clearPass(bend,next) || !keepsDry(here,bend))continue;
            if(void* put=v2Put(road(u),index))*static_cast<V2*>(put)=bend;
            step=bend;v=step-here;straight=toward(here,step,travel);
            ahead=unit(v);across={ahead.y,-ahead.x};
            d=dot(delta,ahead);side=dot(delta,across);
            if(std::abs(side)>=clear)continue;
        }
        nearest=d;
        double dodge=std::abs(side)>.004?(side>0?1.:-1.):(u->ident%2?1.:-1.);
        give=-dodge*std::min(1.37,(clear-std::abs(side))/std::max(.106,d)*1.57)*(1.-step01(.52,.795,d));
    }
    if(std::abs(give)<.008)return straight;
    V2 dir=unit(ahead+mul(across,give)),goal=here+mul(dir,travel);
    if(passable(goal) && passable(here+mul(dir,std::min(.19,len(v)))) && keepsDry(here,goal))return goal;
    return straight;
}
static double room(Row* u,Row* o){
    if(read(u->attack_style)==GUARDIAN || read(o->attack_style)==GUARDIAN){
        if(kin(whole(u->team))!=kin(whole(o->team)))return .302;
        if(truth(u->auto_chase) || truth(o->auto_chase) || truth(u->foe) || truth(o->foe))return .328;
    }
    return .688;
}
static V2 press(Row* u,bool anchored){
    V2 p=u->p->v,push{};I team=whole(u->team);
    auto one=[&](Row* o){
        if(!o || !o->whole || o==u || truth(o->ship) || truth(o->garrison) || truth(o->moving) || truth(o->ragdoll) || num(o->hp)<=0 || (anchored && kin(whole(o->team))==kin(team)))return;
        V2 sep=p-o->p->v;
        double space=room(u,o);
        if(len2(sep)<space*space)push=push+mul(unit(sep),space-len(sep));
    };
    if(inStep && live.size()==crowd.size()){
        for(int i:around(p))if(dist2(p,crowd[i])<.48)one(live[i]);
    } else for(Row* o:live)if(o && o->whole && len2(p-o->p->v)<.48)one(o);
    return push;
}
static void separate(Row* u,double dt){
    V2 push=press(u,false);
    if(push.x==0 && push.y==0)return;
    V2 p=u->p->v,next=p+mul(mul(push,dt),4.);
    if(!passable(next) || !keepsDry(p,next))return;
    putV(u->p,next);
    if(len2(next-p)>dt*dt*.009 && !truth(u->ragdoll) && num(u->stun)<=0){
        Var d=v2var(next-p),t=fvar(dt);
        tell(c_kernel_sway,{&u->hold,&d,&t});
    }
}

// ---- the body on the ground. The transform written in a tick is exact.
// Between ticks glide() shows a point on the way from the last one.
// A freed object leaves its ID behind in the unit, so the engine is asked for
// the ID every time. Never hand node_ or anim_ to ptrcall without this check.
static void* living(const Var* v){return v->type==T_OBJECT && v->raw[0]?byInstance(v->raw[0]):nullptr;}
static bool nodes(Row* u){
    void *n=living(u->node),*a=living(u->anim);
    if(n && a && n==u->node_ && a==u->anim_ && u->nodeRaw==u->node->raw[0] && u->animRaw==u->anim->raw[0])return true;
    u->node_=n;u->anim_=a;u->nodeRaw=u->node->raw[0];u->animRaw=u->anim->raw[0];u->posed=false;
    return n && a;
}
static void place(Row* u,double ground){
    if(truth(u->ship) || truth(u->ragdoll) || truth(u->garrison) || !nodes(u))return;
    V2 p=u->p->v;double yaw=num(u->yaw),lift=num(u->flight_height);
    if(std::isnan(ground))ground=altitude(p);
    if(u->posed && same(p,u->stand) && yaw==u->standYaw && ground==u->standGround && lift==u->standLift){
        Pose at;ptrcall(bGetPose,u->node_,nullptr,&at);
        if(!std::memcmp(&at,&u->now,sizeof at)){u->was=u->now;u->placed=tick;u->glide=false;return;}
        if(u->glide && !std::memcmp(&at,&u->shown,sizeof at)){
            Ref in[]={&u->now};ptrcall(bSetPose,u->node_,in,nullptr);
            u->was=u->now;u->shown=u->now;u->fresh=true;u->placed=tick;u->glide=false;return;
        }
    }
    double t=p.x/R,l=p.y/R,st=fn(uSin,t),ct=fn(uCos,t),cl=fn(uCos,l);
    V3 up{float(st*cl),float(-fn(uSin,l)),float(ct*cl)},right{float(ct),0.f,float(-st)};
    V3 z{right.y*up.z-right.z*up.y,right.z*up.x-right.x*up.z,right.x*up.y-right.y*up.x};
    float basis[9]={right.x,up.x,z.x,right.y,up.y,z.y,right.z,up.z,z.z};
    Pose q;Ref in[]={&up,&yaw};
    mTurn(basis,in,q.m,2);
    float radius=float(R+std::max(0.,ground)+(.012+lift));
    q.m[9]=up.x*radius;q.m[10]=up.y*radius;q.m[11]=up.z*radius;
    Ref out[]={&q};ptrcall(bSetPose,u->node_,out,nullptr);
    bool near_=u->posed && tick-u->placed<=2 && dist2(p,u->stand)<.09;
    u->was=near_?u->now:q;u->now=q;u->shown=q;u->fresh=true;
    u->span=near_?double(std::max<I>(1,tick-u->placed)):1.;
    u->glide=near_;u->posed=true;u->placed=tick;
    u->stand=p;u->standYaw=yaw;u->standGround=ground;u->standLift=lift;
}
static I glide(double part){
    I n=0;
    audit("glide");
    for(Row* u:live){
        if(!u || !u->glide || !u->whole || !u->node_)continue;
        turnOf=u->ident;
        if(u->nodeRaw!=u->node->raw[0] || num(u->hp)<=0 || truth(u->ship) || truth(u->ragdoll) || truth(u->garrison) || num(u->air)>0){u->glide=false;continue;}
        if(living(u->node)!=u->node_){u->glide=u->posed=false;u->node_=u->anim_=nullptr;continue;}
        Pose at;ptrcall(bGetPose,u->node_,nullptr,&at);
        if(std::memcmp(&at,&u->shown,sizeof at)){u->glide=false;continue;}
        float k=float(std::clamp((double(tick-u->placed)+part)/u->span,0.,1.));
        Pose q;
        for(int i=0;i<12;i++)q.m[i]=u->was.m[i]+(u->now.m[i]-u->was.m[i])*k;
        if(k>=1)q=u->now;
        else {
            // Straighten the blended axes. A turn in one tick is under 18 degrees.
            float* m=q.m;
            float a=1.f/std::sqrt(m[1]*m[1]+m[4]*m[4]+m[7]*m[7]);m[1]*=a;m[4]*=a;m[7]*=a;
            float d=m[0]*m[1]+m[3]*m[4]+m[6]*m[7];m[0]-=d*m[1];m[3]-=d*m[4];m[6]-=d*m[7];
            float b=1.f/std::sqrt(m[0]*m[0]+m[3]*m[3]+m[6]*m[6]);m[0]*=b;m[3]*=b;m[6]*=b;
            m[2]=m[3]*m[7]-m[6]*m[4];m[5]=m[6]*m[1]-m[0]*m[7];m[8]=m[0]*m[4]-m[3]*m[1];
        }
        Ref in[]={&q};ptrcall(bSetPose,u->node_,in,nullptr);
        u->shown=q;u->fresh=true;n++;
        if(k>=1)u->glide=false;
    }
    return n;
}

// ---- which clip plays, and how fast
static uintptr_t playing(void* player){
    uintptr_t name=0;ptrcall(bAnim,player,nullptr,&name);
    uintptr_t at=name;if(name)dropName(&name);
    return at;
}
static double real(GDExtensionMethodBindPtr b,void* o){double r=0;ptrcall(b,o,nullptr,&r);return r;}
static Name guards[4],rests[5];
static void play(void* o,Name& n,double blend,double rate){GDExtensionBool end=0;Ref in[]={&n.d,&blend,&rate,&end};ptrcall(bPlay,o,in,nullptr);}
static void seek(void* o,double at){GDExtensionBool update=0,only=0;Ref in[]={&at,&update,&only};ptrcall(bSeek,o,in,nullptr);}
// fposmod for the always positive identities
static double part(double v){return std::fmod(v,.9999);}
static void run(Row* u,V2 before,double dt){
    if(!nodes(u))return;
    V2 at=u->p->v,travel=at-before,motion=travel;
    motion.x=float(double(motion.x)*fn(uCos,(double(at.y)+before.y)*.5/R));
    double bias=len2(travel)>.0000001?angleTo(motion,travel):0.;
    double height=R;
    if(u->posed)height=std::sqrt(u->now.m[9]*u->now.m[9]+u->now.m[10]*u->now.m[10]+u->now.m[11]*u->now.m[11]);
    double speed=len(motion)*std::max(1.,height/R)/std::max(.001,dt);
    double rate=std::clamp(speed/1.545,.131,1.527);
    if(playing(u->anim_)!=n_running.d){
        // Start near a supporting ankle, see UnitMotion.run.
        play(u->anim_,n_running,.139,rate);
        double phase=u->ident%2==0?.482:.927,variation=(part(double(u->ident)*.41421356)-.5)*.117;
        seek(u->anim_,real(bLength,u->anim_)*(phase+variation));
    } else {
        double current=real(bRate,u->anim_)/std::max(std::abs(real(bScale,u->anim_)),.0001);
        if(std::abs(current-rate)>.015)play(u->anim_,n_running,0.,rate);
    }
    if(std::abs(bias)>.008){Var b=fvar(bias),t=fvar(dt);tell(c_kernel_steer,{&u->hold,&b,&t});}
}
static void pose(Row* u,bool moving,bool fighting,V2 before,double dt){
    if(moving){run(u,before,dt);return;}
    if(!nodes(u))return;
    uintptr_t clip=playing(u->anim_);
    if(fighting && num(u->stun)<=0){
        Word arm=read(u->attack_style);
        Name* want=arm==GUARDIAN?&guards[truth(u->punch_step)?0:1]:arm==ARCHER?&guards[2]:nullptr;
        if(want){
            if(clip==want->d)return;
            GDExtensionBool known=0;Ref in[]={&want->d};ptrcall(bHas,u->anim_,in,&known);
            if(known){
                double seed=part(double(u->ident)*.61803399);
                play(u->anim_,*want,.184,.93+.244*seed);seek(u->anim_,.075+.767*seed);
                return;
            }
        }
        Var r=ask(combat,c_kernel_guard,{&u->hold});bool held=truth(&r);clear(r);
        if(held)return;
    }
    for(auto& n:rests)if(clip==n.d)return;
    tell(c_kernel_idle,{&u->hold});
}
static void footfall(Row* u){
    if(!hearing || !nodes(u) || playing(u->anim_)!=n_running.d)return;
    if(hearing==2){
        if((tick+u->ident)&1)return;
        Var r=ask(mixer,c_foot,{&u->hold});clear(r);return;
    }
    double phase=real(bAt,u->anim_)/std::max(.001,real(bLength,u->anim_));
    int plant=phase<.359375 || phase>=.828125?0:1;
    if(u->plant<0){u->seen=mixClock;u->plant=plant;return;}
    if(mixClock-u->seen>.19)u->plant=plant;
    u->seen=mixClock;
    if(u->plant==plant)return;
    u->plant=plant;
    Var r=ask(mixer,c_foot_down,{&u->hold});clear(r);
}

// ---- one fighter, one step: main.gd step_unit
static void drain(Var* v,double by){if(num(v)!=0)putF(v,std::max(0.,num(v)-by));}
static void step(Row* u,double dt){
    drain(u->reveal,dt);drain(u->rally,dt);drain(u->clean,dt);
    double haste=num(u->rally)>0?1.38:1.;
    drain(u->cd,dt*haste);drain(u->cast,dt);drain(u->stun,dt);drain(u->flash,dt);
    if(u->panic->i)putI(u->panic,u->panic->i-1);
    if(truth(u->ragdoll))return;
    V2 initial=u->p->v;
    double ground=altitude(initial);
    if(num(u->stun)>0 && num(u->delay)>0)tell(c_stop_attack,{&u->hold});
    if(num(u->delay)>0){
        putF(u->delay,num(u->delay)-dt);
        if(num(u->delay)<=.00001){putF(u->delay,0);tell(c_monitor_strike,{&u->hold});}
    }
    Var t=fvar(dt);
    if(!passable(u->p->v)){Var h=fvar(ground);tell(c_kernel_shore,{&u->hold,&t,&h});}
    if(whole(u->rev)!=revision){
        putI(u->rev,revision);
        if(whole(u->index)<roadLen(u))tell(c_kernel_route,{&u->hold});
    }
    bool other=false,chosen=false;
    Row* enemy=u->panic->i>0?nullptr:targets(u,dt,other,chosen);
    Var strange=none();
    if(other){strange=chosen?ask(combat,c_target_mark,{&u->hold}):ask(combat,c_monitor_targets,{&u->hold,&t});refresh();}
    bool fighting=enemy || strange.type==T_DICT;
    auto roadSize=[&]{return roadLen(u);};
    V2 next{};
    bool moving=!fighting && num(u->cast)<=.04 && num(u->stun)<=0 && whole(u->index)<roadSize() && roadAt(u,whole(u->index),next);
    double heading=num(u->yaw);
    V2 before=u->p->v;
    if(fighting){static Var hot=fvar(4.5);GDExtensionBool ok;setNamed(&game,&ns.hostile.d,&hot,&ok);}
    if(moving){
        V2 diff=next-before;
        if(len(diff)>.02)heading=PI/2-angle(diff);
        putF(u->speed,toward1(num(u->speed),(truth(u->panic)?1.48:together || whole(u->team)==0?1.10:.99)*haste,dt*6.8));
        V2 to=passStep(u,next,dt*num(u->speed));
        putV(u->p,to);
        if(dist2(before,to)>.000002)heading=PI/2-angle(to-before);
        if(snow && (!u->last_step || len2(to-u->last_step->v)>=.461*.461))tell(c_kernel_print,{&u->hold});
        V2 mark;   // the footprint call may have changed the route
        if(roadAt(u,whole(u->index),mark) && dist(mark,to)<.025){
            putI(u->index,whole(u->index)+1);
            if(whole(u->index)>=roadSize())putB(u->order,false);
        }
        footfall(u);
    } else if(fighting && num(u->stun)<=0){
        const Var* foe=enemy?&enemy->hold:&strange;
        if(enemy)heading=PI*.5-angle(enemy->p->v-u->p->v);
        else {Var h=ask(combat,c_facing,{&u->hold,foe});heading=num(&h);clear(h);}
        if(num(u->cd)<=0 && num(u->cast)<=0 && std::abs(fn(uDiff,num(u->yaw),heading))<.22)tell(c_monitor_start,{&u->hold,foe});
    }
    if(!moving && num(u->speed)!=0)putF(u->speed,0);
    if(num(u->stun)<=0 && num(u->yaw)!=heading)putF(u->yaw,fn(uRotate,num(u->yaw),heading,dt*12.5));
    if(num(u->cast)<=.05)pose(u,moving,fighting,before,dt);
    if(truth(u->moving)!=moving)putB(u->moving,moving);
    if(!moving && num(u->delay)<=0)separate(u,dt);
    if(u->chain->type==T_DICT && sizeOf(dictSize,body(u->chain))>0 && has(body(u->chain),k_fire))tell(c_kernel_pray,{&u->hold,&t});
    place(u,same(initial,u->p->v)?ground:NAN);
    clear(strange);
}
static bool ordinary(Row* u){
    return u->whole && u->drill && (!on(u->mustered) || u->front) && u->panic->type==INT && !truth(u->ship) && !truth(u->garrison)
        && num(u->air)<=0 && num(u->debark)<=0 && num(u->drown)<=0 && !truth(u->home_phase) && !on(u->egress) && !on(u->kneel)
        && (u->job!=HAND || !u->swing || num(u->swing)<=0);
}
static bool soaked(V2 p,double h){return h<-.135 || (h<-.016 && !passable(p));}
static void begin(){
    inStep=true;stamp++;
    refresh();
    size_t n=live.size();
    if(rows.size()>n+96){
        for(Row* r:live)if(r)r->at=stamp;
        for(auto it=rows.begin();it!=rows.end();){if(it->second->at!=stamp){release(it->second);it=rows.erase(it);}else ++it;}
    }
    if(cells.size()>6000)cells.clear();
    crowd.resize(n);hasEcho=false;indexed=n>=76;
    for(size_t i=0;i<n;i++){
        Row* r=live[i];
        if(!r || !r->whole){crowd[i]={1e9f,1e9f};continue;}
        if(r->job==ECHO)hasEcho=true;
        crowd[i]=r->p->v;plot(crowd[i],int(i));
    }
}
// args: dt, tick, stagger, parity, previous, next, snow, mix clock, hearing
static void advance(const GDExtensionConstVariantPtr* a){
    double dt=num((const Var*)a[0]);tick=whole((const Var*)a[1]);
    bool stagger=truth((const Var*)a[2]);I parity=whole((const Var*)a[3]);
    void* previous=body((Var*)a[4]);void* next=body((Var*)a[5]);
    snow=truth((const Var*)a[6]);mixClock=num((const Var*)a[7]);hearing=whole((const Var*)a[8]);
    begin();
    bool late=sizeOf(dictSize,previous)>0;
    std::vector<Row*> list=live;
    for(size_t i=0;i<list.size();i++){
        Row* u=list[i];
        if(!u || !u->whole){continue;}
        if(num(u->hp)<=0)continue;
        turnOf=u->ident;
        if(sizeOf(dictSize,body(&u->hold))!=u->size)attach(u);
        if(!u->id)continue;
        double delta=dt;
        if(u->front){
            if(late && has(previous,*u->id))delta+=dt;
            else if(stagger && (u->ident&1)==parity && (u->job==GUARDIAN || u->job==SLINGER) && !truth(u->panic) && !truth(u->ragdoll) && !truth(u->ship)
                && !truth(u->garrison) && !truth(u->transport) && !truth(u->trance) && num(u->air)<=0 && num(u->drown)<=0 && num(u->stun)<=0
                && (!truth(u->delay) || num(u->delay)>dt) && !truth(u->order)){
                putB(static_cast<Var*>(dictPut(next,u->id)),true);
                continue;
            }
        }
        if(!byHand && ordinary(u) && !soaked(u->p->v,altitude(u->p->v))){natives++;step(u,delta);}
        else {scripts++;Var d=fvar(delta);tell(c_kernel_step,{&u->hold,&d});}
        if(u->p)moved(int(i),u->p->v);
    }
    inStep=false;
}

// ---- falling bodies: ragdoll.gd gravity, constrain and the contact loop of
// ground(), on the solver's own arrays. Keep the tables equal to that file.
static V3 operator+(V3 a,V3 b){return {a.x+b.x,a.y+b.y,a.z+b.z};}
static V3 operator-(V3 a,V3 b){return {a.x-b.x,a.y-b.y,a.z-b.z};}
static V3 mul(V3 a,double k){float f=float(k);return {a.x*f,a.y*f,a.z*f};}
static double dot(V3 a,V3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
static double len2(V3 a){return a.x*a.x+a.y*a.y+a.z*a.z;}
static double len(V3 a){return std::sqrt(a.x*a.x+a.y*a.y+a.z*a.z);}
static V3 unit(V3 a){float l=a.x*a.x+a.y*a.y+a.z*a.z;if(l==0)return {0,0,0};l=std::sqrt(l);return {a.x/l,a.y/l,a.z/l};}
constexpr int JOINTS=15,LINKS=27;
static const int PAIRS[LINKS*2]={0,1,1,2,0,2,3,6,9,12,0,3,0,6,1,3,1,6,2,3,2,6,0,9,0,12,1,9,1,12,3,9,6,12,3,12,6,9,3,4,4,5,6,7,7,8,9,10,10,11,12,13,13,14};
static const double WEIGHT[JOINTS]={.46,.49,.59,.78,1.,1.24,.78,1.,1.24,.76,.98,1.08,.76,.98,1.08};
constexpr double STEP=.0125;
static V3* joints(const Var* v){
    if(v->type!=T_V3S)return nullptr;
    void* a=internalOf(GDExtensionVariantType(T_V3S))(const_cast<Var*>(v));
    return sizeOf(v3Size,a)==JOINTS?static_cast<V3*>(v3Put(a,0)):nullptr;
}
static const float* floats(const Var* v,I n){
    if(v->type!=T_F32)return nullptr;
    void* a=internalOf(GDExtensionVariantType(T_F32))(const_cast<Var*>(v));
    return sizeOf(f32Size,a)==n?f32At(a,0):nullptr;
}
static V3 vec3(const Var* v){V3 r;std::memcpy(&r,&v->raw[0],sizeof r);return r;}
static bool flex(V3* p,V3* past,const float* lengths,double growth,V3 fall,double damp,I rounds){
    for(int i=0;i<JOINTS;i++){V3 a=p[i],v=mul(a-past[i],damp);past[i]=a;p[i]=a+v+fall;}
    for(I turn=0;turn<rounds;turn++){
        for(int i=0;i<LINKS;i++){
            int a=PAIRS[i*2],b=PAIRS[i*2+1];
            V3 d=p[b]-p[a];double l=len(d);
            if(l<.0001)continue;
            V3 change=mul(d,(1.-double(lengths[i])/l)/(WEIGHT[a]+WEIGHT[b]));
            p[a]=p[a]+mul(change,WEIGHT[a]);p[b]=p[b]-mul(change,WEIGHT[b]);
        }
        for(int a=3;a<=12;a+=3){
            V3 d=p[a+2]-p[a];double least=(a<9?.064:.102)*growth,q=len2(d);
            if(q<least*least && q>.00001)p[a+2]=p[a]+mul(unit(d),least);
        }
        V3 gap=p[10]-p[13];
        if(len2(gap)<.0072*growth*growth){
            V3 sep=mul(mul(unit(gap),.085*growth-len(gap)),.5);
            p[10]=p[10]+sep;p[13]=p[13]-sep;
        }
        for(int a:{4,5,7,8}){V3 d=p[a]-p[1];if(len2(d)<.0064*growth*growth)p[a]=p[1]+mul(mul(unit(d),.08),growth);}
    }
    return true;
}
static I touching=0;
static double rest(V3* p,V3* past,const float* sole,V3 anchor,V3 plane,double sunk,double incline,bool rough,double growth,double impact){
    touching=0;
    for(int i=0;i<JOINTS;i++){
        double depth=double(sole[i])-dot(p[i]-anchor,plane)-sunk;
        if(rough && depth>-.36*growth){
            V2 at{float(fn(uAtan2,p[i].x,p[i].z)),float(-fn(uAsin,std::clamp(double(unit(p[i]).y),-1.,1.)))};
            depth=double(sole[i])-(len(p[i])-R-std::max(0.,altitude(mul(at,R))))*incline;
        }
        if(depth<=0)continue;
        touching++;
        V3 v=p[i]-past[i];
        p[i]=p[i]+mul(plane,std::min(depth,.106));
        double speed=dot(v,plane);
        impact=std::max(impact,-speed/STEP);
        past[i]=p[i]-mul(v-mul(plane,speed),i==0?.68:.77)-mul(plane,std::max(0.,-speed)*.175);
    }
    return impact;
}

// ---- fallen soldiers drawn by the crowd. ragdoll.gd render() and hinges() and
// unit_rise.gd straighten(), without a Skeleton3D: the pose goes as joint
// matrices into one row of the crowd's "falls" sheet. Keep both files equal.
struct D3 {double x,y,z;};
static D3 operator+(D3 a,D3 b){return {a.x+b.x,a.y+b.y,a.z+b.z};}
static D3 operator-(D3 a,D3 b){return {a.x-b.x,a.y-b.y,a.z-b.z};}
static D3 operator*(D3 a,double k){return {a.x*k,a.y*k,a.z*k};}
static double dot(D3 a,D3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
static D3 cross(D3 a,D3 b){return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
static double len(D3 a){return std::sqrt(dot(a,a));}
static D3 unit(D3 a){double l=len(a);return l>0?a*(1./l):D3{0,0,0};}
static D3 mix(D3 a,D3 b,double t){return a+(b-a)*t;}
static D3 wide(V3 a){return {a.x,a.y,a.z};}
struct Q {double x,y,z,w;};
static Q operator*(Q a,Q b){return {a.w*b.x+a.x*b.w+a.y*b.z-a.z*b.y,a.w*b.y+a.y*b.w+a.z*b.x-a.x*b.z,a.w*b.z+a.z*b.w+a.x*b.y-a.y*b.x,a.w*b.w-a.x*b.x-a.y*b.y-a.z*b.z};}
static Q inv(Q a){return {-a.x,-a.y,-a.z,a.w};}
static double dot(Q a,Q b){return a.x*b.x+a.y*b.y+a.z*b.z+a.w*b.w;}
static Q unit(Q a){double l=std::sqrt(dot(a,a));if(l<1e-12)return {0,0,0,1};l=1./l;return {a.x*l,a.y*l,a.z*l,a.w*l};}
static D3 turn(Q q,D3 v){D3 u{q.x,q.y,q.z},t=cross(u,v)*2.;return v+t*q.w+cross(u,t);}
static Q about(D3 axis,double angle){double s=std::sin(angle*.5);return {axis.x*s,axis.y*s,axis.z*s,std::cos(angle*.5)};}
static Q between(D3 a,D3 b){
    D3 c=cross(a,b);double d=dot(a,b);
    if(d<-.99999)return {0,1,0,0};
    double s=std::sqrt((1.+d)*2.);return {c.x/s,c.y/s,c.z/s,s*.5};
}
static double angle(Q a,Q b){double d=dot(a,b);return std::acos(std::clamp(d*d*2.-1.,-1.,1.));}
static Q slerp(Q a,Q b,double t){
    double c=dot(a,b);if(c<0){c=-c;b={-b.x,-b.y,-b.z,-b.w};}
    double p=1.-t,q=t;
    if(1.-c>1e-6){double o=std::acos(std::min(1.,c)),s=std::sin(o);p=std::sin(p*o)/s;q=std::sin(q*o)/s;}
    return unit(Q{a.x*p+b.x*q,a.y*p+b.y*q,a.z*p+b.z*q,a.w*p+b.w*q});
}
// Row-major rotation (with scale) and a place.
struct M {double r[9];D3 o;};
static D3 operator*(const M& a,D3 v){return {a.r[0]*v.x+a.r[1]*v.y+a.r[2]*v.z+a.o.x,a.r[3]*v.x+a.r[4]*v.y+a.r[5]*v.z+a.o.y,a.r[6]*v.x+a.r[7]*v.y+a.r[8]*v.z+a.o.z};}
static M operator*(const M& a,const M& b){
    M c;
    for(int i=0;i<3;i++)for(int j=0;j<3;j++)c.r[i*3+j]=a.r[i*3]*b.r[j]+a.r[i*3+1]*b.r[3+j]+a.r[i*3+2]*b.r[6+j];
    c.o=a*b.o;return c;
}
static M make(Q q,D3 s,D3 o){
    double x=q.x,y=q.y,z=q.z,w=q.w;
    return {{(1-2*(y*y+z*z))*s.x,2*(x*y-z*w)*s.y,2*(x*z+y*w)*s.z,2*(x*y+z*w)*s.x,(1-2*(x*x+z*z))*s.y,2*(y*z-x*w)*s.z,2*(x*z-y*w)*s.x,2*(y*z+x*w)*s.y,(1-2*(x*x+y*y))*s.z},o};
}
static Q axes(D3 x,D3 y,D3 z){
    double t=x.x+y.y+z.z;Q q;
    if(t>0){double s=std::sqrt(t+1.);q.w=s*.5;s=.5/s;q.x=(y.z-z.y)*s;q.y=(z.x-x.z)*s;q.z=(x.y-y.x)*s;}
    else if(x.x>y.y && x.x>z.z){double s=std::sqrt(1.+x.x-y.y-z.z);q.x=s*.5;s=.5/s;q.w=(y.z-z.y)*s;q.y=(y.x+x.y)*s;q.z=(z.x+x.z)*s;}
    else if(y.y>z.z){double s=std::sqrt(1.-x.x+y.y-z.z);q.y=s*.5;s=.5/s;q.w=(z.x-x.z)*s;q.x=(y.x+x.y)*s;q.z=(z.y+y.z)*s;}
    else {double s=std::sqrt(1.-x.x-y.y+z.z);q.z=s*.5;s=.5/s;q.w=(x.y-y.x)*s;q.x=(z.x+x.z)*s;q.y=(z.y+y.z)*s;}
    return unit(q);
}
static D3 col(const M& m,int j){return {m.r[j],m.r[3+j],m.r[6+j]};}
static Q spin(const M& m){
    D3 x=unit(col(m,0)),y=col(m,1);y=unit(y-x*dot(x,y));
    return axes(x,y,cross(x,y));
}
static M undo(const M& m){
    const double* a=m.r;
    double c0=a[4]*a[8]-a[5]*a[7],c1=a[5]*a[6]-a[3]*a[8],c2=a[3]*a[7]-a[4]*a[6],d=a[0]*c0+a[1]*c1+a[2]*c2;
    d=std::abs(d)>1e-30?1./d:0.;
    M i{{c0*d,(a[2]*a[7]-a[1]*a[8])*d,(a[1]*a[5]-a[2]*a[4])*d,c1*d,(a[0]*a[8]-a[2]*a[6])*d,(a[2]*a[3]-a[0]*a[5])*d,c2*d,(a[1]*a[6]-a[0]*a[7])*d,(a[0]*a[4]-a[1]*a[3])*d},{0,0,0}};
    i.o=(i*m.o)*-1.;return i;
}
static M load(const float* f){return {{f[0],f[1],f[2],f[4],f[5],f[6],f[8],f[9],f[10]},{f[3],f[7],f[11]}};}
static void store(float* f,const M& m){
    for(int i=0;i<3;i++)for(int j=0;j<3;j++)f[i*4+j]=float(m.r[i*3+j]);
    f[3]=float(m.o.x);f[7]=float(m.o.y);f[11]=float(m.o.z);
}
constexpr int BONES=28,BOW=28,SHAFT=29,STRIDE=364,PITS=128,ROW=360,TABLE=40;
struct Rig {
    bool ready=false,bow=false;int parent[BONES],order[BONES],joint[JOINTS],mother[JOINTS],hand=0;
    M tie[BONES],bind[BONES];D3 part[BONES],place[BONES],size[BONES];std::vector<float> rows;
};
static Rig rigs[4];
struct Local {Q q[BONES];D3 hips;Q bow;};
struct Fall {
    int rig=0;I id=0;bool standing=false;
    Local from,goal,shown;Q limb[JOINTS];
    Q parent[JOINTS],rest[JOINTS],back[JOINTS],frame0,refQ,nowQ,bowGrip;D3 dir[JOINTS],refO,refHips,hips,nowO,side;
    V2 bend[4];double clock=0,settle=0,scale=.299;
    float lengths[LINKS];V3 normal,anchor,plane;double incline=1,impact=0;bool rough=false,fresh=true;I revision=-1;V2 sampler{1e6f,0};
};
static Fall pits[PITS];
static void solve(const Rig& r,const Local& l,M* g){
    for(int k=0;k<BONES;k++){
        int b=r.order[k];
        M m=make(l.q[b],r.size[b],b==r.joint[0]?l.hips:r.place[b]);
        g[b]=r.parent[b]<0?m:g[r.parent[b]]*m;
    }
}
static void unfold(const Rig& r,const M* g,Local& l){
    Q q[BONES];
    for(int b=0;b<BONES;b++)q[b]=spin(g[b]);
    for(int b=0;b<BONES;b++)l.q[b]=r.parent[b]<0?q[b]:unit(inv(q[r.parent[b]])*q[b]);
    int h=r.joint[0];l.hips=r.parent[h]<0?g[h].o:undo(g[r.parent[h]])*g[h].o;
}
// One pose of the baked sheet, blended between two rows like the shader does.
static void sample(const Rig& r,double row,float* out){
    int n=int(r.rows.size()/STRIDE),a=std::clamp(int(row),0,n-1),b=std::min(a+1,n-1);float k=float(row-a);
    const float *p=&r.rows[size_t(a)*STRIDE],*q=&r.rows[size_t(b)*STRIDE];
    for(int i=0;i<STRIDE;i++)out[i]=p[i]+(q[i]-p[i])*k;
}
static double clipRow(const float* c,double clock){
    double last=std::floor(c[1]+.5)-1.,f=(clock-c[2])*c[3],mode=c[0]-std::floor(c[0]);
    if(mode<.2)f=std::clamp(f,0.,last);
    else if(mode<.4)f=std::fmod(std::max(f,0.),last);
    else {f=std::fmod(std::max(f,0.),last*2.);if(f>last)f=last*2.-f;}
    return std::floor(c[0])+f;
}
static double wince(double t){
    if(t<=0 || t>=1)return 0;
    if(t<.237)return step01(0,.237,t);
    if(t<.689)return 1.-1.149*step01(.237,.689,t);
    return -.149*(1.-step01(.689,1.,t));
}
static Q spun(D3 r){double a=len(r);return a<.0001?Q{0,0,0,1}:about(r*(1./a),a);}
static void pull(Local& l,const float* pose,const Rig& r){
    M g[BONES];for(int b=0;b<BONES;b++)g[b]=load(pose+b*12)*r.bind[b];
    unfold(r,g,l);
    if(r.bow)l.bow=spin(load(pose+BOW*12));
}
// The pose the shader shows right now, reaction included.
static void drawn(const Rig& r,const float* t,double clock,double now,Local& l){
    float pose[STRIDE];double row=clipRow(t+12,clock);sample(r,row,pose);
    const float* s=t+20;double fresh=s[1]>0?std::clamp((clock-s[0])/s[1],0.,1.):1.;
    if(fresh<1){float old[STRIDE];sample(r,clipRow(t+16,clock),old);float k=float(fresh);for(int i=0;i<ROW;i++)pose[i]=old[i]+(pose[i]-old[i])*k;}
    M g[BONES];for(int b=0;b<BONES;b++)g[b]=load(pose+b*12)*r.bind[b];
    if(now<=s[3]){
        const float *h0=t+24,*h1=t+28,*sp=t+36;
        double p0=(now-h0[3])/std::max(.01f,sp[0]),p1=(now-h1[3])/std::max(.01f,sp[1]),free=pose[ROW+1];
        double f0=wince(p0),f1=wince(p1),k0=wince(p0-.091),k1=wince(p1-.091),c=std::cos(sp[3]),n=std::sin(sp[3]);
        double bx=h0[0]*f0+h1[0]*f1,by=h0[1]*f0+h1[1]*f1,hx=h0[0]*k0+h1[0]*k1,hy=h0[1]*k0+h1[1]*k1,tw=std::clamp(h0[2]*f0+h1[2]*f1,-.258,.258);
        double x=bx*c-by*n,y=bx*n+by*c,u=std::min(1.,.441/std::max(.0001,std::sqrt(x*x+y*y)))*free;bx=x*u;by=y*u;
        x=hx*c-hy*n;y=hx*n+hy*c;u=std::min(1.,.504/std::max(.0001,std::sqrt(x*x+y*y)));hx=x*u;hy=y*u;
        D3 swing{by,tw*free,-bx},lag{hy,tw,-hx},c0{0,1.11,-.03},c1{0,1.43,-.04};
        for(int b=0;b<BONES;b++){
            D3 part=r.part[b];double up=std::clamp(part.x,0.,1.),y0=g[b].o.y,rise=step01(.09,.93,y0);rise+=(1.-rise)*up;
            Q q=spun(swing*(.664*part.x+.336*part.y));D3 o=c0+turn(q,g[b].o-c0);
            if(part.z>.01){Q d=spun((lag*.576-swing*.249)*part.z);o=c1+turn(d,o-c1);q=d*q;}
            o.x+=bx*.365*sp[2]*rise;o.z+=by*.365*sp[2]*rise;o.y-=std::sqrt(bx*bx+by*by)*.158*sp[2]*rise;
            g[b]=make(q,{1,1,1},{0,0,0})*g[b];g[b].o=o;
        }
    }
    unfold(r,g,l);
    if(r.bow)l.bow=spin(load(pose+BOW*12));
}
static Q torso(const D3* x,Q fallback){
    D3 s=unit(x[1]-x[0]),a=unit(x[3]-x[6]+x[9]-x[12]),z=cross(a,s);
    if(dot(z,z)<.001)return fallback;
    z=unit(z);return axes(unit(cross(s,z)),s,z);
}
static void put(const Rig& r,const Local& l,float* sheet){
    M g[BONES];solve(r,l,g);
    for(int b=0;b<BONES;b++)store(sheet+b*12,g[b]*r.tie[b]);
    if(!r.bow)return;
    M bow=make(l.bow,{1,1,1},g[r.hand]*D3{0,.109,0});store(sheet+BOW*12,bow);
    store(sheet+SHAFT*12,make({0,0,0,1},{.0001,.0001,.0001},bow.o));
}
// The body leaves its clip, or its own recovery, exactly as it was drawn.
static bool fallBegin(Fall& f,int role,I id,const float* t,double clock,double now,bool again,V3* p,float* lengths){
    const Rig& r=rigs[role];
    if(!r.ready)return false;
    if(again)f.from=f.shown;
    else {
        drawn(r,t,clock,now,f.from);
        M m=load(t);f.scale=len(col(m,0));f.refQ=spin(m);f.refO=m.o;f.nowQ=f.refQ;f.nowO=f.refO;f.settle=0;
        M g[BONES];solve(r,f.from,g);f.bowGrip=inv(spin(g[r.hand]))*f.from.bow;
    }
    if(again){f.refQ=f.nowQ;f.refO=f.nowO;}
    f.fresh=true;f.revision=-1;f.sampler={1e6f,0};f.impact=0;
    f.shown=f.from;f.rig=role;f.id=id;f.standing=false;f.clock=0;
    M g[BONES],stand=make(f.refQ,{f.scale,f.scale,f.scale},f.refO);solve(r,f.from,g);
    D3 x[JOINTS];
    for(int i=0;i<JOINTS;i++){
        int b=r.joint[i];x[i]=stand*g[b].o;p[i]={float(x[i].x),float(x[i].y),float(x[i].z)};
        f.parent[i]=r.parent[b]<0?f.refQ:unit(f.refQ*spin(g[r.parent[b]]));
        f.rest[i]=f.limb[i]=f.from.q[b];f.back[i]=inv(f.parent[i]*f.rest[i]);
    }
    for(int i=0;i<JOINTS;i++)f.dir[i]=i>2 && i%3!=2?unit(x[i+1]-x[i]):D3{0,0,0};
    for(int i=0;i<LINKS;i++)lengths[i]=f.lengths[i]=float(len(x[PAIRS[i*2]]-x[PAIRS[i*2+1]]));
    for(int a=3,w=0;a<=12;a+=3,w++)f.bend[w]={float(len(x[a+1]-x[a])),float(len(x[a+2]-x[a+1]))};
    f.refHips=x[0];f.hips=turn(inv(f.refQ),x[0]-f.refO);f.frame0=torso(x,{0,0,0,1});f.side=turn(f.refQ,{1,0,0});
    return true;
}
static void fallDraw(Fall& f,const V3* before,const V3* points,double alpha,double age,double rise,double lift,double offset,V2 at,double yaw,float* table,float* sheet,void* node){
    const Rig& r=rigs[f.rig];
    D3 d[JOINTS];for(int i=0;i<JOINTS;i++)d[i]=mix(wide(before[i]),wide(points[i]),alpha);
    Q frame=torso(d,f.frame0),rot=unit(frame*inv(f.frame0)),bq=unit(rot*f.refQ);D3 bo=d[0]+turn(rot,f.refO-f.refHips);
    double dt=std::clamp(age-f.clock,0.,.165),brace=0;f.clock=age;
    if(rise>0){
        double t=at.x/R,l=at.y/R,st=std::sin(t),ct=std::cos(t),cl=std::cos(l);
        D3 up{st*cl,-std::sin(l),ct*cl},right{ct,0,-st};
        Q gq=unit(about(up,yaw)*axes(right,up,cross(right,up)));D3 go=up*(R+std::max(0.,altitude(at))+.012);
        brace=step01(.04,.53,rise)*(1.-step01(.59,1.,rise));
        bq=unit(slerp(bq,gq,rise+.142*brace)*about({1,0,0},.192*brace));
        bo=mix(d[0],go+turn(gq,f.hips),rise-.029*brace)-turn(bq,f.hips);
    }
    double arc=angle(f.nowQ,bq);
    if(arc>20.7*dt && arc>.0001){D3 pivot=bo+turn(bq,f.hips);bq=slerp(f.nowQ,bq,20.7*dt/arc);bo=pivot-turn(bq,f.hips);}
    f.nowQ=bq;f.nowO=bo;
    M view=make(frame,{1,1,1},{0,0,0});D3 fx=col(view,0),fz=col(view,2);
    for(int a=3,w=0;a<=12;a+=3,w++){
        double lx=f.bend[w].x,ly=f.bend[w].y;int b=a+1,c=a+2;D3 ac=d[c]-d[a];
        if(dot(ac,ac)<.000001)continue;
        D3 axis=unit(ac);double l=std::clamp(len(ac),std::max(.023,std::abs(lx-ly)+.002),lx+ly-.0005),k=(lx*lx-ly*ly+l*l)*.5/l,h=std::sqrt(std::max(0.,lx*lx-k*k));
        D3 tangent=d[b]-d[a];tangent=tangent-axis*dot(tangent,axis);
        D3 pole=a>8?fz:fx*(a==3?.61:-.61)-fz*.63;pole=pole-axis*dot(pole,axis);
        D3 p2=unit(pole);tangent=dot(tangent,tangent)<.000001?p2:unit(tangent);
        if(dot(pole,pole)>.01){double n=dot(tangent,p2);if(n<.21)tangent=unit(tangent-p2*(n-.21));}
        d[b]=d[a]+axis*k+tangent*h;d[c]=d[a]+axis*l;
    }
    double weight=step01(0,.103,offset+age)*(1.-rise);
    for(int i=3;i<=12;i+=3){
        Q parent=rot;
        for(int j=0;j<2;j++){
            int b=i+j;D3 way=d[b+1]-d[b];
            if(dot(way,way)<.00001)continue;
            Q b0=parent*f.parent[b],q=between(unit(turn(parent,f.dir[b])),unit(way));
            double limit=j?2.45:2.28,a=2.*std::acos(std::clamp(q.w,-1.,1.));
            if(a>limit)q=slerp({0,0,0,1},q,limit/a);
            Q target=unit(inv(b0)*q*b0*f.rest[b]);
            if(weight<.99999)target=slerp(f.rest[b],target,weight);
            if(brace>.001){
                bool forward=(f.id%2==0)==(i==9);
                double pitch=i>=9?(j==0?(forward?-.837:-.389):(forward?1.29:1.07)):(j==0?-.378:-.609);
                target=unit(about(unit(turn(inv(f.parent[b]),f.side)),pitch*brace)*target);
            }
            double way0=angle(f.limb[b],target),span=dt*(j?24.7:20.6);
            if(way0>span && way0>.0001)target=slerp(f.limb[b],target,span/way0);
            f.limb[b]=target;
            if(j==0)parent=unit(b0*target*f.back[b]);
        }
    }
    f.settle+=dt;
    f.shown=f.from;
    for(int i=3;i<JOINTS;i++)if(i%3!=2)f.shown.q[r.joint[i]]=f.limb[i];
    if(lift>0 && f.standing){
        for(int b=0;b<BONES;b++)f.shown.q[b]=unit(f.shown.q[b]*slerp({0,0,0,1},inv(f.from.q[b])*f.goal.q[b],lift));
        f.shown.hips=mix(f.from.hips,f.goal.hips,lift);
    }
    if(r.bow){
        M g[BONES];solve(r,f.shown,g);
        Q down=about({1,0,0},-1.571);
        f.shown.bow=unit(spin(g[r.hand])*slerp(f.bowGrip,down,step01(0,.148,f.settle)));
        if(lift>0 && f.standing)f.shown.bow=slerp(f.shown.bow,f.goal.bow,lift);
    }
    put(r,f.shown,sheet);
    store(table,make(bq,{f.scale,f.scale,f.scale},bo));
    if(node){
        M m=make(bq,{1,1,1},bo);Pose q;for(int i=0;i<9;i++)q.m[i]=float(m.r[i]);
        q.m[9]=float(bo.x);q.m[10]=float(bo.y);q.m[11]=float(bo.z);
        Ref in[]={&q};ptrcall(bSetPose,node,in,nullptr);
    }
}
// simulate() of ragdoll.gd for one tick on dry land or in the air: two half
// steps, with ground() written out. Returns contacts, plus 256 for a corpse
// that slid into the water.
static void axesAt(V2 p,V3& right,V3& up,V3& z){
    double t=p.x/R,l=p.y/R,st=std::sin(t),ct=std::cos(t),cl=std::cos(l);
    up={float(st*cl),float(-std::sin(l)),float(ct*cl)};right={float(ct),0.f,float(-st)};
    z={right.y*up.z-right.z*up.y,right.z*up.x-right.x*up.z,right.x*up.y-right.y*up.x};
}
static I fallWork(Fall& f,V3* p,V3* past,V3* before,bool moving,V2 at,double lift,V3 takeoff,double age,I rounds,bool corpse,I rev){
    static const float sole[JOINTS]={.068f,.068f,.072f,.041f,.032f,.037f,.041f,.032f,.037f,.045f,.037f,.044f,.045f,.037f,.044f};
    std::memcpy(before,p,sizeof(V3)*JOINTS);
    V3 rx,rz;if(f.fresh){axesAt(at,rx,f.normal,rz);f.fresh=false;}
    V3 fall=mul(f.normal,-13.28*(STEP*STEP)),aim{};
    if(moving){
        V3 up;axesAt(at,rx,up,rz);V3 rest0=mul(f.normal,.205);double k=step01(0,.235,age);
        aim=mul(up,R+std::max(0.,altitude(at))+lift)+takeoff+mul(rest0-takeoff,k);
    }
    I hits=0,wet=0;
    for(int j=0;j<2;j++){
        flex(p,past,f.lengths,1.,fall,moving?.978:.994,rounds);
        if(moving){V3 d=mul(aim-p[0],j?.81:.42);for(int i=0;i<JOINTS;i++){p[i]=p[i]+d;past[i]=past[i]+d;}continue;}
        V2 pos=mul(V2{float(std::atan2(p[0].x,p[0].z)),float(-std::asin(std::clamp(double(unit(p[0]).y),-1.,1.)))},R);
        if(rev<0 || f.revision!=rev || dist2(f.sampler,pos)>.00172){
            f.revision=rev;f.sampler=pos;axesAt(pos,rx,f.normal,rz);
            double h=altitude(pos);f.anchor=mul(f.normal,R+std::max(0.,h));
            double e=std::max(0.,altitude(pos+V2{.23f,0})),w=std::max(0.,altitude(pos-V2{.23f,0})),s=std::max(0.,altitude(pos+V2{0,.23f})),n=std::max(0.,altitude(pos-V2{0,.23f}));
            double dx=.46*std::max(.28,std::cos(pos.y/R))*(R+std::max(h,0.))/R,sx=std::clamp((e-w)/dx,-1.46,1.46),sy=std::clamp((s-n)/.46,-1.46,1.46);
            f.plane=unit(f.normal-mul(rx,sx)-mul(rz,sy));f.incline=dot(f.plane,f.normal);
            f.rough=f.incline<.937 || std::max(std::abs(e+w-h*2.),std::abs(s+n-h*2.))>.042;
            if(h<-.038 && corpse)wet=256;
        }
        f.impact=rest(p,past,sole,f.anchor,f.plane,0.,f.incline,f.rough,1.,f.impact);hits+=touching;
    }
    return hits|wet;
}
static float* writable(const Var* v,I least){
    if(v->type!=T_F32)return nullptr;
    void* a=internalOf(GDExtensionVariantType(T_F32))(const_cast<Var*>(v));
    return sizeOf(f32Size,a)>=least?static_cast<float*>(f32Put(a,0)):nullptr;
}
static const int32_t* numbers(const Var* v,I n){
    if(v->type!=GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY)return nullptr;
    void* a=internalOf(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY)(const_cast<Var*>(v));
    return sizeOf(i32Size,a)==n?static_cast<const int32_t*>(i32At(a,0)):nullptr;
}

// ---- health bars over the field: field_marks.gd unit() and quiet(), with the
// tests of hud.gd scene_marks() in front. Keep the numbers equal to those files.
struct Ink {float r,g,b,a;};
struct Box {float x,y,w,h;};
static std::vector<V2> barAt,barUv;
static std::vector<Ink> barInk;
static int barCount=0,barLast=0;
static void quad(double x,double y,double w,double h,const Box& uv,Ink c){
    float l=float(x),t=float(y),r=float(x)+float(w),b=float(y)+float(h);
    V2 at[]={{l,t},{r,t},{r,b},{l,b}},tx[]={{uv.x,uv.y},{uv.x+uv.w,uv.y},{uv.x+uv.w,uv.y+uv.h},{uv.x,uv.y+uv.h}};
    for(int i=0;i<4;i++){barAt.push_back(at[i]);barUv.push_back(tx[i]);barInk.push_back(c);}
}
static double beside(const float* chip,V2 p,double half,double above,double y){
    return chip[2]>0 && p.x+half>chip[0] && p.x-half<double(chip[0])+chip[2]?std::max(y,double(chip[1])+chip[3]+above):y;
}
// view: lens 16, eye 3, half 2, size 2, rim, alpha, header 4, oracle 4, uv of the back 4, uv of white 4 = 41
static V2 bars(const float* v,double now,void* held,I raider,float* rest,I room){
    static const Ink cool{0x85/255.f,0xcc/255.f,1.f,1.f},red{1.f,0x83/255.f,0x68/255.f,1.f},low{1.f,0xb0/255.f,0x4e/255.f,1.f},pale{1.f,1.f,1.f,1.f},fern{0x72/255.f,0xe8/255.f,0x96/255.f,1.f},ochre{1.f,0xd8/255.f,0x6a/255.f,1.f};
    refresh();
    barAt.clear();barUv.clear();barInk.clear();barLast=barCount;barCount=0;
    I left=0;
    V3 eye{v[16],v[17],v[18]};
    double rim=v[23],alpha=v[24];
    Box back{v[33],v[34],v[35],v[36]},white{v[37],v[38],v[39],v[40]};
    for(size_t i=0;i<live.size();i++){
        Row* u=live[i];
        if(!u || !u->whole || !u->max || !u->ward || !nodes(u))return {-1.f,0.f};   // unknown build of person: the script draws them all
        double hp=num(u->hp),top=num(u->max),flash=num(u->flash);
        bool hero=truth(u->hero),marked=u->ident==raider,echo=u->job==ECHO,stunned=num(u->stun)>0;
        bool extra=hero || marked || echo || stunned || (u->job==TURNCOAT && !truth(u->team)) || truth(u->ward) || truth(u->veil) || num(u->rally)>0 || num(u->clean)>0;
        if(!extra && hp>=top && flash<=0)continue;
        if(truth(u->ship) || truth(u->garrison) || num(u->drown)>0)continue;
        if(extra && left<room)rest[left++]=float(i);
        if(!(hp<top || flash>0))continue;
        double ratio=std::clamp(hp/top,0.,1.);double* b=u->bar;
        bool mine=has(held,*u->id);
        if(!extra && flash<=0 && u->barred && now-b[2]>=4.1 && !(ratio<.35 || ratio<b[0]-.0005 || b[1]>ratio+.004 || mine)){b[0]=b[1]=ratio;b[3]=now;continue;}
        Pose at;ptrcall(bGetPose,u->node_,nullptr,&at);
        V3 root{at.m[9],at.m[10],at.m[11]},up=unit(root);
        if(dot(up,eye)<=rim)continue;
        root=root+mul(up,hero?1.07:.764);
        float s[4];
        for(int k=0;k<4;k++)s[k]=v[k]*root.x+v[4+k]*root.y+v[8+k]*root.z+v[12+k];
        if(s[3]<=.05 || std::abs(s[0])>s[3] || std::abs(s[1])>s[3])continue;
        V2 pos{float((1.+double(s[0])/s[3])*v[19]),float((1.-double(s[1])/s[3])*v[20])};
        if(pos.x<-40 || pos.y<-40 || pos.x>=v[21]+40 || pos.y>=v[22]+40)continue;
        if(stunned)pos.y-=3;
        if(pos.y<100){
            double above=marked?36.:hero || echo?23.:15.,y=pos.y;
            if(y-above<62.){y=beside(v+25,pos,17.,above,y);y=beside(v+29,pos,17.,above,y);}
            if(y>pos.y)continue;
        }
        if(!u->barred){u->barred=true;b[0]=b[1]=ratio;b[2]=flash>0?now:-9.;b[3]=now;}
        if(ratio<b[0]-.0005 || flash>0)b[2]=now;
        b[0]=ratio;
        double dt=std::clamp(now-b[3],0.,.1);b[3]=now;
        b[1]=b[1]>ratio?std::max(ratio,b[1]-dt*std::max(.55,(b[1]-ratio)*4.)):ratio;
        bool keep=mine || hero || marked || ratio<.35;
        double fresh=1.-step01(3.6,4.1,now-b[2]);
        if(!keep && fresh<=0)continue;
        barCount++;
        bool small=barLast>24 && !keep;
        double a=alpha*(keep?1.:fresh)*(small?.85:1.);
        if(a<.02)continue;
        double w=small?13.:hero?27.:21.,y=std::round(double(pos.y)),x=std::round(pos.x-w*.5),tall=small?2.:3.;
        quad(x-2,y-3,w+4,tall+4,back,{1,1,1,float(a)});
        if(b[1]>ratio+.004)quad(x+w*ratio,y-1,w*(b[1]-ratio),tall,white,{1.f,.93f,.80f,float(.92*a)});
        Ink c=flash>.08?pale:ratio<.26?low:(!truth(u->team) || on(u->untouchable))?cool:red;
        if(together && flash<=.08 && ratio>=.26){I t=whole(u->team);c=t==1?red:t==2?fern:t==3?ochre:cool;}
        c.a=float(a);quad(x,y-1,std::max(1.,w*ratio),tall,white,c);
        quad(x,y-1,std::max(1.,w*ratio),1.,white,{1,1,1,float(.34*a)});
    }
    return {float(barAt.size()/4),float(left)};
}

// ---- what the script can call
static const Var* arg(const GDExtensionConstVariantPtr* a,int i){return static_cast<const Var*>(a[i]);}
// Every ArmyKernel shares one state. A call out of a running step must not pull
// it away from under the fighters: it is refused, and said aloud.
static bool busy(const char* what){
    if(inStep){std::fprintf(stderr,"ERROR: ArmyKernel.%s inside a step, refused\n",what);std::fflush(stderr);}
    return inStep;
}
struct Method {const char* name;int count;Var (*run)(const GDExtensionConstVariantPtr*);};
static Method methods[]={
    // bind(combat, game, world, mixbus, nav, radius, expedition, guardian reach, slinger reach)
    {"bind",9,[](const GDExtensionConstVariantPtr* a){
        if(!usable || busy("bind"))return ivar(0);
        forget();
        copyVar(&combat,a[0]);copyVar(&game,a[1]);copyVar(&world,a[2]);copyVar(&mixer,a[3]);
        copyVar(&navVar,a[4]);nav=objectIn(&navVar);R=num(arg(a,5));expedition=truth(arg(a,6));
        reachGuardian=num(arg(a,7));reachSlinger=num(arg(a,8));
        cells.clear();tick=0;calls=natives=scripts=0;
        return ivar(nav?1:0);
    }},
    // by_hand(true): a rule the kernel does not know is in force, every step
    // goes through step_unit. The grid and the searches stay native.
    {"by_hand",1,[](const GDExtensionConstVariantPtr* a){byHand=truth(arg(a,0));return none();}},
    // sides(alliance of row 0, 1, 2, 3, several tribes): friend and foe.
    {"sides",5,[](const GDExtensionConstVariantPtr* a){
        for(int i=0;i<4;i++)sides[i]=whole(arg(a,i));
        together=truth(arg(a,4));return none();
    }},
    {"release",0,[](const GDExtensionConstVariantPtr*){if(!busy("release"))forget();return none();}},
    // touch(u): call it after erasing a key from a unit, its addresses are read again
    {"touch",1,[](const GDExtensionConstVariantPtr* a){
        auto it=arg(a,0)->type==T_DICT?rows.find(arg(a,0)->ptr):rows.end();
        if(it==rows.end())return ivar(0);
        attach(it->second);return ivar(1);
    }},
    {"ground",1,[](const GDExtensionConstVariantPtr* a){
        if(arg(a,0)->type!=T_F32)return ivar(0);
        void* p=internalOf(GDExtensionVariantType(T_F32))(const_cast<Var*>(arg(a,0)));
        I n=sizeOf(f32Size,p);
        if(n<512*256){land.clear();return ivar(0);}
        const float* f=f32At(p,0);land.assign(f,f+n);return ivar(1);
    }},
    {"raise",2,[](const GDExtensionConstVariantPtr* a){
        I i=whole(arg(a,0));if(i>=0 && size_t(i)<land.size())land[size_t(i)]=float(num(arg(a,1)));return none();
    }},
    // height(point), spot(point, lift): globe.gd altitude and spot
    {"height",1,[](const GDExtensionConstVariantPtr* a){return fvar(altitude(arg(a,0)->v));}},
    {"spot",2,[](const GDExtensionConstVariantPtr* a){
        V2 p=arg(a,0)->v;double t=p.x/R,l=p.y/R,c=fn(uCos,l);
        V3 up{float(fn(uSin,t)*c),float(-fn(uSin,l)),float(fn(uCos,t)*c)};
        float k=float(R+std::max(0.,altitude(p))+num(arg(a,1)));
        Var v=none();v.type=GDEXTENSION_VARIANT_TYPE_VECTOR3;V3 q{up.x*k,up.y*k,up.z*k};std::memcpy(&v.raw[0],&q,sizeof q);
        return v;
    }},
    {"advance",9,[](const GDExtensionConstVariantPtr* a){if(usable && nav && !busy("advance"))advance(a);return none();}},
    {"find",1,[](const GDExtensionConstVariantPtr* a){Row* r=rowOf(arg(a,0));return ivar(r && r->whole?findUnit(r):0);}},
    {"pass_step",3,[](const GDExtensionConstVariantPtr* a){Row* r=rowOf(arg(a,0));return v2var(r && r->whole?passStep(r,arg(a,1)->v,num(arg(a,2))):arg(a,1)->v);}},
    {"press",2,[](const GDExtensionConstVariantPtr* a){Row* r=rowOf(arg(a,0));return v2var(r && r->whole?press(r,truth(arg(a,1))):V2{});}},
    {"place",3,[](const GDExtensionConstVariantPtr* a){
        Row* r=rowOf(arg(a,0));if(!r || !r->whole)return ivar(0);
        tick=whole(arg(a,2));place(r,num(arg(a,1)));return ivar(1);
    }},
    {"glide",1,[](const GDExtensionConstVariantPtr* a){return ivar(glide(num(arg(a,0))));}},
    // seat(u, slot): an instanced crowd draws this person from row "slot" of its
    // table (40 floats a row, the first 12 are the pose). -1 gives the row back.
    {"seat",2,[](const GDExtensionConstVariantPtr* a){
        Row* r=rowOf(arg(a,0));if(!r)return ivar(0);
        r->seat=int(whole(arg(a,1)));r->fresh=r->posed;return ivar(1);
    }},
    // paint(table, scale) -> rows written. Call it every frame after glide.
    {"paint",2,[](const GDExtensionConstVariantPtr* a){
        if(arg(a,0)->type!=T_F32)return ivar(0);
        void* p=internalOf(GDExtensionVariantType(T_F32))(const_cast<Var*>(arg(a,0)));
        I n=sizeOf(f32Size,p),done=0;if(n<40)return ivar(0);
        float* t=static_cast<float*>(f32Put(p,0));float k=float(num(arg(a,1)));
        for(Row* u:live){
            if(!u || !u->fresh || u->seat<0 || (I(u->seat)+1)*40>n || !u->posed)continue;
            u->fresh=false;done++;
            float* o=t+I(u->seat)*40;const float* m=u->shown.m;
            for(int i=0;i<3;i++){o[i*4]=m[i*3]*k;o[i*4+1]=m[i*3+1]*k;o[i*4+2]=m[i*3+2]*k;o[i*4+3]=m[9+i];}
        }
        return ivar(done);
    }},
    // bars(view, now, chosen ids, raider, rest) -> quads, people the script still marks
    {"bars",5,[](const GDExtensionConstVariantPtr* a){
        if(!usable || !nav || arg(a,2)->type!=T_DICT || arg(a,4)->type!=T_F32)return v2var({-1.f,0.f});
        const float* v=floats(arg(a,0),41);if(!v)return v2var({-1.f,0.f});
        void* p=internalOf(GDExtensionVariantType(T_F32))(const_cast<Var*>(arg(a,4)));I room=sizeOf(f32Size,p);
        return v2var(bars(v,num(arg(a,1)),body(const_cast<Var*>(arg(a,2))),whole(arg(a,3)),room?static_cast<float*>(f32Put(p,0)):nullptr,room));
    }},
    // bars_fill(points, uvs, colours): the corners of those quads
    {"bars_fill",3,[](const GDExtensionConstVariantPtr* a){
        I n=I(barAt.size());
        if(!n || arg(a,0)->type!=T_V2S || arg(a,1)->type!=T_V2S || arg(a,2)->type!=T_INKS)return ivar(0);
        void* p=internalOf(GDExtensionVariantType(T_V2S))(const_cast<Var*>(arg(a,0)));
        void* q=internalOf(GDExtensionVariantType(T_V2S))(const_cast<Var*>(arg(a,1)));
        void* c=internalOf(GDExtensionVariantType(T_INKS))(const_cast<Var*>(arg(a,2)));
        if(sizeOf(v2Size,p)!=n || sizeOf(v2Size,q)!=n || sizeOf(inkSize,c)!=n)return ivar(0);
        std::memcpy(v2Put(p,0),barAt.data(),size_t(n)*sizeof(V2));std::memcpy(v2Put(q,0),barUv.data(),size_t(n)*sizeof(V2));
        std::memcpy(inkPut(c,0),barInk.data(),size_t(n)*sizeof(Ink));return ivar(n);
    }},
    // people(gate) -> own people and rivals inside a gate's ring, heroes twice
    {"people",1,[](const GDExtensionConstVariantPtr* a){
        V2 p=arg(a,0)->v,out{};
        for(Row* u:live){
            if(!u || !u->whole || dist(u->p->v,p)>=3.95)continue;
            if(on(u->untouchable) || truth(u->ship) || truth(u->ragdoll) || truth(u->garrison) || truth(u->panic) || truth(u->home_phase) || u->job==ECHO || num(u->air)>0 || num(u->debark)>0 || num(u->hp)<=0 || num(u->drown)>0)continue;
            float n=truth(u->hero)?2.f:1.f;
            if(whole(u->team)==0)out.x+=n;else out.y+=n;
        }
        return v2var(out);
    }},
    // flex(points, past, lengths, growth, fall, damp, rounds)
    {"flex",7,[](const GDExtensionConstVariantPtr* a){
        V3 *p=joints(arg(a,0)),*q=joints(arg(a,1));const float* l=floats(arg(a,2),LINKS);
        return ivar(p && q && l && flex(p,q,l,num(arg(a,3)),vec3(arg(a,4)),num(arg(a,5)),whole(arg(a,6)))?1:0);
    }},
    // rest(points, past, sole, anchor, plane, sunk, incline, rough, growth, impact) -> impact, then landed()
    {"rest",10,[](const GDExtensionConstVariantPtr* a){
        V3 *p=joints(arg(a,0)),*q=joints(arg(a,1));const float* s=floats(arg(a,2),JOINTS);
        if(!p || !q || !s)return none();
        return fvar(rest(p,q,s,vec3(arg(a,3)),vec3(arg(a,4)),num(arg(a,5)),num(arg(a,6)),truth(arg(a,7)),num(arg(a,8)),num(arg(a,9))));
    }},
    // cores(mode), core(): see Cores.cpp. Call both from the main thread.
    {"cores",1,[](const GDExtensionConstVariantPtr* a){return ivar(coresAsk(int(whole(arg(a,0)))));}},
    {"core",0,[](const GDExtensionConstVariantPtr*){return ivar(coresHere());}},
    {"landed",0,[](const GDExtensionConstVariantPtr*){return ivar(touching);}},
    // fall_rig(role, parents, inverse binds, body joints, parts, baked rows, bow, left hand)
    {"fall_rig",8,[](const GDExtensionConstVariantPtr* a){
        I n=whole(arg(a,0));if(n<0 || n>3 || !usable || !i32Size)return ivar(0);
        Rig& r=rigs[n];r.ready=false;
        const int32_t *up=numbers(arg(a,1),BONES),*j=numbers(arg(a,3),JOINTS);
        const float *tie=floats(arg(a,2),BONES*12),*part=floats(arg(a,4),BONES*3);
        if(!up || !j || !tie || !part || arg(a,5)->type!=T_F32)return ivar(0);
        void* d=internalOf(GDExtensionVariantType(T_F32))(const_cast<Var*>(arg(a,5)));I size=sizeOf(f32Size,d);
        if(size<STRIDE)return ivar(0);
        const float* from=f32At(d,0);r.rows.assign(from,from+size);r.bow=truth(arg(a,6));r.hand=int(whole(arg(a,7)));
        bool done[BONES]={};int k=0;
        for(int turn0=0;turn0<BONES && k<BONES;turn0++)for(int b=0;b<BONES;b++){
            r.parent[b]=up[b];if(done[b] || up[b]>=BONES || (up[b]>=0 && !done[up[b]]))continue;
            done[b]=true;r.order[k++]=b;
        }
        if(k<BONES || r.hand<0 || r.hand>=BONES)return ivar(0);
        for(int i=0;i<JOINTS;i++){r.joint[i]=j[i];if(j[i]<0 || j[i]>=BONES)return ivar(0);}
        M g[BONES];
        for(int b=0;b<BONES;b++){r.tie[b]=load(tie+b*12);r.bind[b]=undo(r.tie[b]);r.part[b]={part[b*3],part[b*3+1],part[b*3+2]};g[b]=load(&r.rows[size_t(b)*12])*r.bind[b];}
        for(int b=0;b<BONES;b++){
            M l=r.parent[b]<0?g[b]:undo(g[r.parent[b]])*g[b];
            r.place[b]=l.o;r.size[b]={len(col(l,0)),len(col(l,1)),len(col(l,2))};
        }
        r.ready=true;return ivar(1);
    }},
    // fall_begin(pit, role, id, table, slot, crowd clock, match clock, again, points, lengths)
    {"fall_begin",10,[](const GDExtensionConstVariantPtr* a){
        I pit=whole(arg(a,0)),role=whole(arg(a,1)),slot=whole(arg(a,4));
        float *t=writable(arg(a,3),(slot+1)*TABLE),*l=writable(arg(a,9),LINKS);V3* p=joints(arg(a,8));
        if(pit<0 || pit>=PITS || role<0 || role>3 || slot<0 || !t || !l || !p)return ivar(0);
        return ivar(fallBegin(pits[pit],int(role),whole(arg(a,2)),t+slot*TABLE,num(arg(a,5)),num(arg(a,6)),truth(arg(a,7)),p,l)?1:0);
    }},
    // fall_throw(pit, points, past, impulse, spin, p): the loop of release(), its clock back at zero
    {"fall_throw",6,[](const GDExtensionConstVariantPtr* a){
        I pit=whole(arg(a,0));V3 *p=joints(arg(a,1)),*q=joints(arg(a,2));if(pit<0 || pit>=PITS || !p || !q)return ivar(0);
        V3 kick=vec3(arg(a,3)),w=vec3(arg(a,4)),x,y,z;axesAt(arg(a,5)->v,x,y,z);
        for(int i=0;i<JOINTS;i++){
            V3 r=p[i]-p[0],v=kick+V3{w.y*r.z-w.z*r.y,w.z*r.x-w.x*r.z,w.x*r.y-w.y*r.x};
            if(i>2 && i%3==2)v=v+mul(x,i<9?.66:-.66);
            q[i]=p[i]-mul(v,STEP);
        }
        pits[pit].clock=0;return ivar(1);
    }},
    {"fall_reset",1,[](const GDExtensionConstVariantPtr* a){I pit=whole(arg(a,0));if(pit>=0 && pit<PITS)pits[pit].clock=0;return none();}},
    {"fall_hit",1,[](const GDExtensionConstVariantPtr* a){I pit=whole(arg(a,0));return fvar(pit>=0 && pit<PITS?pits[pit].impact:0.);}},
    // fall_work(pit, points, past, before, in flight, p, height, takeoff, age, rounds, corpse, world revision or -1)
    {"fall_work",12,[](const GDExtensionConstVariantPtr* a){
        I pit=whole(arg(a,0));V3 *p=joints(arg(a,1)),*q=joints(arg(a,2)),*b=joints(arg(a,3));
        if(pit<0 || pit>=PITS || !p || !q || !b)return ivar(0);
        return ivar(fallWork(pits[pit],p,q,b,truth(arg(a,4)),arg(a,5)->v,num(arg(a,6)),vec3(arg(a,7)),num(arg(a,8)),whole(arg(a,9)),truth(arg(a,10)),whole(arg(a,11))));
    }},
    // fall_rest(pit, row): the pose of the baked sheet this body will stand up into
    {"fall_rest",2,[](const GDExtensionConstVariantPtr* a){
        I pit=whole(arg(a,0));if(pit<0 || pit>=PITS || !rigs[pits[pit].rig].ready)return ivar(0);
        Fall& f=pits[pit];float pose[STRIDE];sample(rigs[f.rig],num(arg(a,1)),pose);pull(f.goal,pose,rigs[f.rig]);f.standing=true;return ivar(1);
    }},
    // fall_draw(pit, slot, table, sheet, before, points, alpha, time, rise, stand, age offset, p, yaw, node)
    {"fall_draw",14,[](const GDExtensionConstVariantPtr* a){
        I pit=whole(arg(a,0)),slot=whole(arg(a,1));
        if(pit<0 || pit>=PITS || slot<0)return ivar(0);
        float *t=writable(arg(a,2),(slot+1)*TABLE),*s=writable(arg(a,3),(pit+1)*ROW);V3 *b=joints(arg(a,4)),*p=joints(arg(a,5));
        if(!t || !s || !b || !p || !rigs[pits[pit].rig].ready)return ivar(0);
        fallDraw(pits[pit],b,p,num(arg(a,6)),num(arg(a,7)),num(arg(a,8)),num(arg(a,9)),num(arg(a,10)),arg(a,11)->v,num(arg(a,12)),t+slot*TABLE,s+pit*ROW,objectIn(arg(a,13)));
        return ivar(1);
    }},
    // fall_read(pit, out): 28 joints at the impact, the stand then, the stand now (12 each), 8 limb turns (4 each)
    {"fall_read",2,[](const GDExtensionConstVariantPtr* a){
        I pit=whole(arg(a,0));float* o=writable(arg(a,1),BONES*12+24+32);
        if(pit<0 || pit>=PITS || !o)return ivar(0);
        const Fall& f=pits[pit];const Rig& r=rigs[f.rig];
        for(int b=0;b<BONES;b++)store(o+b*12,make(f.from.q[b],r.size[b],b==r.joint[0]?f.from.hips:r.place[b]));
        store(o+BONES*12,make(f.refQ,{1,1,1},f.refO));store(o+BONES*12+12,make(f.nowQ,{1,1,1},f.nowO));
        float* q=o+BONES*12+24;
        for(int i=3;i<JOINTS;i++)if(i%3!=2){*q++=float(f.limb[i].x);*q++=float(f.limb[i].y);*q++=float(f.limb[i].z);*q++=float(f.limb[i].w);}
        return ivar(1);
    }},
    // cost("") starts the price list, cost("monitor_strike") reads (us, calls)
    {"cost",1,[](const GDExtensionConstVariantPtr* a){
        const Var* v=arg(a,0);
        if(v->type!=T_NAME){prices.clear();pricing=true;return ivar(0);}
        auto it=prices.find(uintptr_t(v->ptr));V2 r{};
        if(it!=prices.end())r={float(it->second.us),float(it->second.n)};
        return v2var(r);
    }},
    // walker(point, squared reach, sailors too) -> anyone up and moving close by
    {"walker",3,[](const GDExtensionConstVariantPtr* a){
        V2 p=arg(a,0)->v;double reach=num(arg(a,1));bool sail=truth(arg(a,2));
        for(Row* u:live){
            if(!u || !u->whole || dist2(u->p->v,p)>=reach)continue;
            if(num(u->hp)<=0 || truth(u->garrison) || truth(u->ragdoll))continue;
            if(sail?truth(u->moving) || truth(u->ship):truth(u->moving) && !truth(u->ship) && u->job!=ECHO)return ivar(1);
        }
        return ivar(0);
    }},
    // near(i, point, squared reach) -> roster place of the next one inside, from i on
    {"near",3,[](const GDExtensionConstVariantPtr* a){
        V2 p=arg(a,1)->v;double reach=num(arg(a,2));
        for(size_t i=size_t(whole(arg(a,0)));i<live.size();i++)if(!live[i] || !live[i]->whole || dist2(live[i]->p->v,p)<=reach)return ivar(I(i));
        return ivar(-1);
    }},
    // hand(i) -> roster place of the next builder, from i on
    {"hand",1,[](const GDExtensionConstVariantPtr* a){
        if(usable && nav)refresh();
        for(size_t i=size_t(whole(arg(a,0)));i<live.size();i++)if(!live[i] || !live[i]->whole || live[i]->job==HAND)return ivar(I(i));
        return ivar(-1);
    }},
    // folk() -> everybody who came from the red side, or -1
    {"folk",0,[](const GDExtensionConstVariantPtr*){
        if(usable && nav)refresh();
        I n=0;
        for(Row* u:live){if(!u || !u->whole)return ivar(-1);if(truth(u->home_team?u->home_team:u->team) && u->job!=ECHO)n++;}
        return ivar(n);
    }},
    {"sync",0,[](const GDExtensionConstVariantPtr*){if(usable && nav)refresh();return ivar(I(live.size()));}},
    {"count",1,[](const GDExtensionConstVariantPtr* a){I k=whole(arg(a,0));return ivar(k==0?calls:k==1?natives:k==2?scripts:I(rows.size()));}},
};
static void called(void* user,GDExtensionClassInstancePtr,const GDExtensionConstVariantPtr* args,GDExtensionInt n,GDExtensionVariantPtr ret,GDExtensionCallError* error){
    Method& m=*static_cast<Method*>(user);
    error->error=GDEXTENSION_CALL_OK;
    Var r=none();
    if(n!=m.count){error->error=n<m.count?GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS:GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;error->expected=m.count;}
    else {r=m.run(args);}
    std::memcpy(ret,&r,sizeof r);
}
static void ptrCalled(void* user,GDExtensionClassInstancePtr,const Ref* args,GDExtensionTypePtr ret){
    Method& m=*static_cast<Method*>(user);
    Var r=m.run(reinterpret_cast<const GDExtensionConstVariantPtr*>(args));if(ret)std::memcpy(ret,&r,sizeof r);
}
static Name className,baseName;
static GDExtensionObjectPtr born(void*,GDExtensionBool){
    GDExtensionObjectPtr o=construct(&baseName.d);
    static int self;setInstance(o,&className.d,&self);
    return o;
}
// Reading a field by address relies on two facts about this engine build:
// where a Variant keeps its value, and that a dictionary never moves one.
static bool checkLayout(){
    Var f=none();double d=1.25;fromType(GDEXTENSION_VARIANT_TYPE_FLOAT)(&f,&d);
    Var v=none();V2 w{3.f,4.f};fromType(GDEXTENSION_VARIANT_TYPE_VECTOR2)(&v,&w);
    if(f.type!=FLOAT || f.f!=1.25 || v.type!=VECTOR2 || v.v.x!=3.f || v.v.y!=4.f)return false;
    GDExtensionPtrConstructor make=constructor(GDEXTENSION_VARIANT_TYPE_DICTIONARY,0);
    uintptr_t raw=0;make(&raw,nullptr);
    Var dict=none();fromType(GDEXTENSION_VARIANT_TYPE_DICTIONARY)(&dict,&raw);
    if(dict.type!=T_DICT || uintptr_t(dict.ptr)!=raw)return false;
    Var key=ivar(7);
    Var* first=static_cast<Var*>(dictPut(body(&dict),&key));*first=fvar(2.5);
    for(I i=100;i<600;i++){Var k=ivar(i);*static_cast<Var*>(dictPut(body(&dict),&k))=ivar(i);}
    Var* again=static_cast<Var*>(dictPut(body(&dict),&key));
    bool good=first==again && again->type==FLOAT && again->f==2.5;
    freeVar(&dict);
    destructor(GDEXTENSION_VARIANT_TYPE_DICTIONARY)(&raw);
    return good;
}
static void initialize(void*,GDExtensionInitializationLevel level){
    if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;
    auto method=[](int type,const char* n,I hash){Name s;s.set(n);auto f=builtin(GDExtensionVariantType(type),&s.d,hash);dropName(&s.d);return f;};
    auto tool=[](const char* n,I hash){Name s;s.set(n);auto f=utility(&s.d,hash);dropName(&s.d);return f;};
    auto bound=[](const char* c,const char* n,I hash){Name a,b;a.set(c);b.set(n);auto f=bindOf(&a.d,&b.d,hash);dropName(&a.d);dropName(&b.d);return f;};
    dictSize=method(T_DICT,"size",3173160232LL);dictHas=method(T_DICT,"has",3680194679LL);
    arraySize=method(T_ARRAY,"size",3173160232LL);v2Size=method(T_V2S,"size",3173160232LL);v3Size=method(T_V3S,"size",3173160232LL);f32Size=method(T_F32,"size",3173160232LL);i32Size=method(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY,"size",3173160232LL);inkSize=method(T_INKS,"size",3173160232LL);
    mAngle=method(VECTOR2,"angle",466405837LL);mAngleTo=method(VECTOR2,"angle_to",3819070308LL);
    mTurn=method(GDEXTENSION_VARIANT_TYPE_BASIS,"rotated",1998708965LL);
    uSin=tool("sin",2140049587LL);uCos=tool("cos",2140049587LL);uDiff=tool("angle_difference",92296394LL);uRotate=tool("rotate_toward",998901048LL);uAtan2=tool("atan2",92296394LL);uAsin=tool("asin",2140049587LL);
    bSolid=bound("AStarGrid2D","is_point_solid",3900751641LL);bInside=bound("AStarGrid2D","is_in_boundsv",3900751641LL);
    bSetPose=bound("Node3D","set_transform",2952846383LL);bGetPose=bound("Node3D","get_transform",3229777777LL);
    bAnim=bound("AnimationPlayer","get_current_animation",2002593661LL);bPlay=bound("AnimationPlayer","play",3118260607LL);
    bRate=bound("AnimationPlayer","get_playing_speed",1740695150LL);bScale=bound("AnimationPlayer","get_speed_scale",1740695150LL);
    bAt=bound("AnimationPlayer","get_current_animation_position",1740695150LL);bLength=bound("AnimationPlayer","get_current_animation_length",1740695150LL);
    bSeek=bound("AnimationPlayer","seek",1807872683LL);bHas=bound("AnimationMixer","has_animation",2619796661LL);
    nameVar=fromType(GDExtensionVariantType(T_NAME));stringVar=fromType(GDEXTENSION_VARIANT_TYPE_STRING);
    objectOf=toType(GDExtensionVariantType(T_OBJECT));
    usable=dictSize && dictHas && arraySize && v2Size && f32Size && inkSize && mAngle && mAngleTo && mTurn && uSin && uCos && uDiff && uRotate && uAtan2 && uAsin && v3Size && bSolid && bInside
        && bSetPose && bGetPose && bAnim && bPlay && bSeek && bHas && bRate && bScale && bAt && bLength && nameVar && stringVar && objectOf && checkLayout();
    // A different engine build: do not appear at all, the script takes over.
    if(!usable)return;
    auto keyVar=[](Var& v,const char* s){Name n;n.set(s);nameVar(&v,&n.d);dropName(&n.d);};
#define SETKEY(n) keyVar(k_##n,#n);
    FIELDS(SETKEY) EXTRAS(SETKEY) keyVar(k_fire,"fire");
#define SETCALL(n) c_##n.set(#n);
    CALLS(SETCALL)
    uintptr_t text=0;makeString(&text,"unit");stringVar(&s_unit,&text);dropString(&text);
    n_running.set("Running");n_empty.set("");
    guards[0].set("guard_left");guards[1].set("guard_right");guards[2].set("bow_ready");guards[3].set("staff_ready");
    const char* r[]={"idle","idle_west","idle_east","idle_low","idle_high"};for(int i=0;i<5;i++)rests[i].set(r[i]);
    ns.units.set("units");ns.revision.set("revision");ns.displaced_tick.set("displaced_tick");ns.tick_count.set("tick_count");ns.hostile.set("hostile");ns.clock.set("clock");ns.state.set("state");
    className.set("ArmyKernel");baseName.set("RefCounted");
    uintptr_t blank=0;
    GDExtensionClassCreationInfo6 info{};info.icon_path=&blank;info.is_exposed=true;
    info.create_instance_func=born;info.free_instance_func=[](void*,GDExtensionClassInstancePtr){};
    info.get_virtual_func=[](void*,GDExtensionConstStringNamePtr,uint32_t)->GDExtensionClassCallVirtual{return nullptr;};
    addClass(library,&className.d,&baseName.d,&info);
    Name label;label.set("value");
    for(auto& m:methods){
        Name title;title.set(m.name);
        GDExtensionClassMethodInfo mi{};GDExtensionPropertyInfo result{},in[16]{};GDExtensionClassMethodArgumentMetadata meta[16]{};
        auto fill=[&](GDExtensionPropertyInfo& p){p.type=GDEXTENSION_VARIANT_TYPE_NIL;p.name=&label.d;p.class_name=&n_empty.d;p.usage=6|131072;p.hint_string=&blank;};
        fill(result);for(auto& p:in)fill(p);
        mi.name=&title.d;mi.method_userdata=&m;mi.call_func=called;mi.ptrcall_func=ptrCalled;mi.method_flags=GDEXTENSION_METHOD_FLAG_NORMAL;
        mi.has_return_value=true;mi.return_value_info=&result;mi.argument_count=uint32_t(m.count);mi.arguments_info=in;mi.arguments_metadata=meta;
        addMethod(library,&className.d,&mi);
        dropName(&title.d);
    }
    dropName(&label.d);
}
static void shutdown(void*,GDExtensionInitializationLevel level){
    if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;
    if(!usable)return;
    forget();
    removeClass(library,&className.d);
#define DROPKEY(n) freeVar(&k_##n);
    FIELDS(DROPKEY) EXTRAS(DROPKEY) freeVar(&k_fire);freeVar(&s_unit);
    usable=false;
}
}
OPEN_CALL GDExtensionBool army_kernel_init(GDExtensionInterfaceGetProcAddress get,GDExtensionClassLibraryPtr lib,GDExtensionInitialization* init){
    using namespace army;
    library=lib;
#define LOAD(type,name,label) name=reinterpret_cast<GDExtensionInterface##type>(get(label));if(!name)return false;
    API(LOAD)
    internalOf=reinterpret_cast<GDExtensionInterfaceGetVariantGetInternalPtrFunc>(get("variant_get_ptr_internal_getter"));
    byInstance=reinterpret_cast<GDExtensionInterfaceObjectGetInstanceFromId>(get("object_get_instance_from_id"));
    if(!internalOf || !byInstance)return false;
    dropName=destructor(GDExtensionVariantType(T_NAME));dropString=destructor(GDEXTENSION_VARIANT_TYPE_STRING);
    init->minimum_initialization_level=GDEXTENSION_INITIALIZATION_SCENE;
    init->userdata=nullptr;init->initialize=initialize;init->deinitialize=shutdown;
    return true;
}
