import BackstopRegisterFinish

namespace Program.BackstopRegisterStored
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
open BackstopRegisterOutput (Output Writes)
open FundBuffer (Source)
open OwnerTriple (logged)
open BackstopRegisterOutput (save)
open BackstopRegisterEvents (emit)
open BackstopRegisterPost (reserve)
open BackstopRegisterWire (finish)
open GovernProof (Success)
open BackstopRegisterFunds (Trace Paid)
open MarketReservesFrame (Record)
open MarketReservesSpace (Zone)
open BankSetupMap (Outside)
open CreateBank (funds)

structure Records (t : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (f : Fixed)
    (k : Bumps) : Prop where
  owner : funds t q.o = f.o.funds.toNat-total rt f
  b : BytesAt t (dataPtr q.b) (budget msg f)
  src : BytesAt t (dataPtr q.src) (debited msg f)
  root : Assets t q.root rt f.root 1698 (margin msg f k.root)
  pos : Assets t q.pos rt f.pos 157 (position msg f k.pos)
  cap : Assets t q.cap rt f.cap 127 (capacity msg f k.cap)

theorem restore {n : Nat} {r : Row} {a b : Bytes} (z : Zone p)
    (orig : Assets s p rt r n a) (fr : Window s t (p.toNat+40) (p.toNat+88))
    (im : BytesAt t (dataPtr p) b) (widthOut : b.length = n) :
    Assets t p rt r n b := by
  obtain ⟨_,_,ow,coin,len,_,pad⟩ := z
  exact ⟨(congrArg UInt64.toNat (fr.word (p:=p+ABI.accLamportsOffset)
      (by omega) (by omega) (by omega))).trans orig.balance,
    fr.bytesAt orig.owner (by omega) (by rw [asBytes,width];omega),
    (fr.word (by omega) (by omega) (by omega)).trans orig.size,im,widthOut⟩

theorem records (layout : Layout q f) (ready : Ready s q rt msg f) (o : Output s t q msg f k) :
    Records t q rt msg f k := by
  have low := ready.low
  have rz := layout.root
  have pz := layout.pos
  have cz := layout.cap
  obtain ⟨l0,l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,l11,l12,l13,
    ⟨_,rk,ro,rf,rs,rd,_⟩,⟨_,pk,po,pf,ps,pd,_⟩,⟨_,ck,co,cf,cs,cd,_⟩,rp,pc,ci⟩ := layout
  have payer : Window s t (q.o+ABI.accLamportsOffset).toNat (keyPtr q.c).toNat :=
    fun j ge lt => o.frame j (by omega) (by unfold BackstopRegisterOutput.Outside inSpanNat;omega)
  exact ⟨(congrArg UInt64.toNat (payer.word (p:=q.o+ABI.accLamportsOffset) (by omega)
    (by omega) (Nat.le_of_lt (keyPtr q.c).toNat_lt))).trans ready.owner,o.b,o.src,
    restore rz ready.root (fun j ge lt => o.frame j (by omega)
      (by unfold BackstopRegisterOutput.Outside inSpanNat;omega)) o.root o.rootLen,
    restore pz ready.pos (fun j ge lt => o.frame j (by omega)
      (by unfold BackstopRegisterOutput.Outside inSpanNat;omega)) o.pos o.posLen,
    restore cz ready.cap (fun j ge lt => o.frame j (by omega)
      (by unfold BackstopRegisterOutput.Outside inSpanNat;omega)) o.cap o.capLen⟩

/-- The only caller bytes that can change are the owner's balance, two
existing data records, and the three System-created records. -/
def Away (q : Slots) (f : Fixed) (j : Ptr) :=
  Outside q.o q.root 1698 j ∧ Outside q.o q.pos 157 j ∧ Outside q.o q.cap 127 j ∧
  ¬inSpanNat (dataPtr q.b) f.b.raw.data.length j ∧ ¬inSpanNat (dataPtr q.src) f.src.raw.data.length j

theorem outside (lay : Layout q f) {j : Ptr} (away : Away q f j) :
    BackstopRegisterOutput.Outside q f j := by
  have r := lay.root.owner
  have p := lay.pos.owner
  have c := lay.cap.owner
  have x := lay.root.data
  have y := lay.pos.data
  have z := lay.cap.data
  have rsz : (1698:Ptr).toNat = 1698 := rfl
  have psz : (157:Ptr).toNat = 157 := rfl
  have csz : (127:Ptr).toNat = 127 := rfl
  unfold Away Outside inSpanNat at away
  unfold BackstopRegisterOutput.Outside inSpanNat
  omega

structure Written (s t : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (f : Fixed)
    (k : Bumps) : Prop extends Records t q rt msg f k where
  initial : funds s q.o = f.o.funds.toNat
  frame : ∀ j, s.stackSp.toNat ≤ j.toNat → Away q f j → t.mem j = s.mem j
  logged : t.logs = (OwnerTriple.logged s (logs s.slot msg f k)).logs
  calls : ∃ a b c, Trace s a b c q k ∧ Paid s a b c q rt f ∧
    traceOf t = traceOf (OwnerTriple.logged c (logs s.slot msg f k))

theorem written {a b c : SvmState} (lay : Layout q f) (initial : funds s q.o = f.o.funds.toNat)
    (tr : Trace s a b c q k) (paid : Paid s a b c q rt f) (clock : c.slot = s.slot)
    (fr : GovernInput.Frame c u 472) (ready : Ready u q rt msg f)
    (out : Output u t q msg f k) (events : traceOf t = traceOf (logged u (logs u.slot msg f k))) :
    Written s t q rt msg f k := by
  have st := BackstopRegisterReady.staticMemory paid
  have stack := st.stack
  have level := fr.level
  have slot : u.slot = s.slot := Eq.trans (congrArg (fun x => x.2.1) fr.trace) clock
  rw [slot,LaneEndTail.logs fr.trace] at events
  refine ⟨records lay ready out,initial,?_,?_,a,b,c,tr,paid,events⟩
  · intro j ge h
    exact (out.frame j (by omega) (outside lay h)).trans ((fr.keep j (by omega)).trans
      (st.frame j ge h.1 h.2.1 h.2.2.1))
  · have same : t.logs = (logged c (logs s.slot msg f k)).logs :=
      congrArg (fun z => z.2.2.1) events
    rw [same]
    simp only [logged,st.logs]

end Program.BackstopRegisterStored
