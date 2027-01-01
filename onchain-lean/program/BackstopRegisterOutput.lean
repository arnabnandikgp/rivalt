import BackstopRegisterWriters

namespace Program.BackstopRegisterOutput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
open BackstopRegisterWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open BackstopRegisterSpace (Layout)
open BackstopRegisterReady (Ready Assets)
open BackstopRegisterPost (Effect)
open FundChunk (Chunk part)
open Creation (zeros)
open Governance (asBytes)
open MarketReservesFrame (Window)
open CollectLogLevel (Stable bind copy)
open BackstopRegisterWriters (Root Pos Cap)

def Outside (q : Slots) (f : Fixed) (j : Ptr) :=
  ¬inSpanNat (dataPtr q.b) f.b.raw.data.length j ∧
  ¬inSpanNat (dataPtr q.src) f.src.raw.data.length j ∧ ¬inSpanNat (dataPtr q.root) 1698 j ∧
  ¬inSpanNat (dataPtr q.pos) 157 j ∧ ¬inSpanNat (dataPtr q.cap) 127 j

structure Output (s t : SvmState) (q : Slots) (msg : Bytes) (f : Fixed) (k : Bumps) : Prop where
  b : BytesAt t (dataPtr q.b) (budget msg f)
  src : BytesAt t (dataPtr q.src) (debited msg f)
  root : BytesAt t (dataPtr q.root) (margin msg f k.root)
  pos : BytesAt t (dataPtr q.pos) (position msg f k.pos)
  cap : BytesAt t (dataPtr q.cap) (capacity msg f k.cap)
  rootLen : (margin msg f k.root).length = 1698
  posLen : (position msg f k.pos).length = 157
  capLen : (capacity msg f k.cap).length = 127
  frame : ∀ j, s.stackSp.toNat ≤ j.toNat → Outside q f j → t.mem j = s.mem j

structure Writes (s t : SvmState) (q : Slots) (msg : Bytes) (f : Fixed) (k : Bumps)
    : Prop extends Output s t q msg f k where
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

theorem sizeBudget (msg : Bytes) (f : Fixed) (fit : 76 ≤ f.b.raw.data.length) :
    (budget msg f).length = f.b.raw.data.length := by
  have first := (overwrite f.b.raw.data (encode 8 (bseq f+1)) 68 (by rw [width];omega)).1
  exact (overwrite _ _ _ (by rw [width,first];omega)).1.trans first

theorem sizeSource (msg : Bytes) (f : Fixed) (fit : 162 ≤ f.src.raw.data.length) :
    (debited msg f).length = f.src.raw.data.length := by
  have first := (overwrite f.src.raw.data (encode 8 (cash f-amount msg)) 83 (by rw [width];omega)).1
  exact (overwrite _ _ _ (by rw [width,first];omega)).1.trans first

theorem sized (head : header rt f) (msg : Bytes) :
    (budget msg f).length = f.b.raw.data.length ∧ (debited msg f).length = f.src.raw.data.length :=
  ⟨sizeBudget msg f head.2.1.1.2.1,sizeSource msg f head.2.1.2.2.1.2.1⟩

variable (layout : Layout q f)
include layout

theorem writes (head : header rt f) (e : Effect s t q msg f) (r : Root t u q msg f k)
    (p : Pos u v q msg f k) (c : Cap v w q msg f k) : Writes s w q msg f k := by
  obtain ⟨bs,ms⟩ := sized head msg
  obtain ⟨l0,l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,l11,l12,l13,
    ⟨_,rk,ro,rf,rs,rd,_⟩,⟨_,pk,po,pf,ps,pd,_⟩,⟨_,ck,co,cf,cs,cd,_⟩,rp,pc,ci⟩ := layout
  have root := p.keep r.write.data (.inr (by rw [r.len];omega))
  have left := r.keep e.b (.inr (by rw [bs];omega))
  have right := r.keep e.src (.inr (by rw [ms];omega))
  refine ⟨⟨c.keep (p.keep left (.inr (by rw [bs];omega))) (.inr (by rw [bs];omega)),
    c.keep (p.keep right (.inr (by rw [ms];omega))) (.inr (by rw [ms];omega)),
    c.keep root (.inr (by rw [r.len];omega)),c.keep p.write.data (.inr (by rw [p.len];omega)),
    c.write.data,r.len,p.len,c.len,?_⟩,c.level.trans (p.level.trans (r.level.trans e.level)),
    c.write.quiet.trans (p.write.quiet.trans (r.write.quiet.trans e.quiet))⟩
  rintro j _ ⟨b,a,x,y,z⟩
  exact (c.frame j z).trans ((p.frame j y).trans ((r.frame j x).trans (e.frame j b a y)))

theorem Output.later (o : Output s t q msg f k) (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (win : Window t u s.stackSp.toNat (2^64)) : Output s u q msg f k := by
  obtain ⟨l0,l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,l11,l12,l13,
    ⟨_,rk,ro,rf,rs,rd,_⟩,⟨_,pk,po,pf,ps,pd,_⟩,⟨_,ck,co,cf,cs,cd,_⟩,rp,pc,ci⟩ := layout
  exact ⟨win.bytesAt o.b (by omega) o.b.fits,win.bytesAt o.src (by omega) o.src.fits,
    win.bytesAt o.root (by omega) o.root.fits,win.bytesAt o.pos (by omega) o.pos.fits,
    win.bytesAt o.cap (by omega) o.cap.fits,o.rootLen,o.posLen,o.capLen,
    fun j ge out => (win j ge j.toNat_lt).trans (o.frame j ge out)⟩

theorem Output.keys (ready : Ready s q rt msg f) (o : Output s t q msg f k) :
    BytesAt t (keyPtr q.src) (asBytes f.src.raw.account.key) ∧
    BytesAt t (keyPtr q.pos) (asBytes f.pos.raw.account.key) ∧
    BytesAt t (keyPtr q.cap) (asBytes f.cap.raw.account.key) := by
  have low := ready.low
  obtain ⟨l0,l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,l11,l12,l13,
    ⟨_,rk,ro,rf,rs,rd,_⟩,⟨_,pk,po,pf,ps,pd,_⟩,⟨_,ck,co,cf,cs,cd,_⟩,rp,pc,ci⟩ := layout
  refine ⟨BankFundMeta.keep ready.parents.src.key.bytes ?_,BankFundMeta.keep ready.pk ?_,
    BankFundMeta.keep ready.ck ?_⟩
  all_goals
    intro j ge lt
    rw [asBytes,width] at lt
    exact o.frame j (by omega) (by unfold Outside inSpanNat;omega)

def save (q : Slots) (k : Bumps) : SolanaM Unit := do
  BackstopRegister.rootData q.root q.d q.o q.ix k.root
  LaneStart.positionData q.root q.m q.pos k.pos
  BackstopRegister.capData q.root q.pos q.cap q.ix k.cap

theorem written (ready : Ready s q rt msg f) (head : header rt f) (wide : 44 ≤ msg.length)
    (e : Effect s t q msg f) (k : Bumps) :
    ∃ w, save q k t = .ok () w ∧ Writes s w q msg f k := by
  have market := head.1.2.2.2.2.2.2.1
  obtain ⟨u,x,r⟩ := BackstopRegisterWriters.root layout ready wide e k
  obtain ⟨v,y,p⟩ := BackstopRegisterWriters.positionData layout ready wide e market r
  obtain ⟨w,z,c⟩ := BackstopRegisterWriters.capData layout ready wide e market r p
  exact ⟨w,(bind_ok_iff ..).mpr ⟨(),u,x,(bind_ok_iff ..).mpr ⟨(),v,y,z⟩⟩,writes layout head e r p c⟩

end Program.BackstopRegisterOutput
