import BackstopRegisterReady
import BackstopRegisterRoot
import BackstopRegisterCapacity
import BackstopRegisterPosition
import LaneStartLevel

namespace Program.BackstopRegisterWriters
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

theorem capLevel (a b c d : Ptr) (cb : UInt8) : Stable (BackstopRegister.capData a b c d cb) := by
  unfold BackstopRegister.capData
  exact bind (by intro s x t h;cases h;rfl) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (by intro s x t h;cases h;rfl) fun _ => by intro s x t h;cases h;rfl

theorem field {b : UInt8} (wide : 83 ≤ f.m.raw.data.length) :
    ((position msg f b).drop 53).take 4 = Governance.field f.m.raw 42 4 := by
  have tag : LaneEndWire.isoTag.length = 8 := rfl
  have a : (Governance.field f.m.raw 42 4).length = 4 := by simp [Governance.field];omega
  generalize eq : Governance.field f.m.raw 42 4 = mid at a
  unfold position LaneStartWire.positionData
  rw [eq]
  simp (disch := simp [tag,width,a]) [List.drop_append,List.drop_eq_nil_of_le,
    Governance.asBytes,width,tag]

theorem lengths {b : UInt8} (wide : 83 ≤ f.m.raw.data.length) :
    (position msg f b).length = 157 ∧ (capacity msg f b).length = 127 ∨ msg.length < 44 := by
  simp only [position,LaneStartWire.positionData,capacity,LaneEndWire.isoTag,Governance.field,
    asBytes,width,zeros,List.length_append,List.length_replicate,List.length_cons,
    List.length_nil,List.length_take,List.length_drop]
  omega

theorem preserve {d : Ptr} {bs : Bytes} (e : Effect s t q msg f)
    (im : BytesAt s d bs)
    (b : d.toNat+bs.length ≤ (dataPtr q.b).toNat ∨
      (dataPtr q.b).toNat+f.b.raw.data.length ≤ d.toNat)
    (a : d.toNat+bs.length ≤ (dataPtr q.src).toNat ∨
      (dataPtr q.src).toNat+f.src.raw.data.length ≤ d.toNat)
    (p : d.toNat+bs.length ≤ (dataPtr q.pos).toNat ∨
      (dataPtr q.pos).toNat+157 ≤ d.toNat) : BytesAt t d bs := by
  apply BankFundMeta.keep im
  intro j ge lt
  apply e.frame j <;> unfold inSpanNat <;> omega

abbrev Root (s t : SvmState) (q : Slots) (msg : Bytes) (f : Fixed) (k : Bumps) :=
  Chunk s t (dataPtr q.root) 1698 (margin msg f k.root)
abbrev Pos (s t : SvmState) (q : Slots) (msg : Bytes) (f : Fixed) (k : Bumps) :=
  Chunk s t (dataPtr q.pos) 157 (position msg f k.pos)
abbrev Cap (s t : SvmState) (q : Slots) (msg : Bytes) (f : Fixed) (k : Bumps) :=
  Chunk s t (dataPtr q.cap) 127 (capacity msg f k.cap)

variable (layout : Layout q f) (ready : Ready s q rt msg f) (wide : 44 ≤ msg.length)

include layout ready wide in
theorem input (head : header rt f) : BackstopRegisterPost.Input s q msg f := by
  obtain ⟨l0,l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,l11,l12,l13,
    ⟨_,rk,ro,rf,rs,rd,_⟩,⟨_,pk,po,pf,ps,pd,_⟩,⟨_,ck,co,cf,cs,cd,_⟩,rp,pc,ci⟩ := layout
  exact ⟨ready.parents.b.bytes,ready.parents.src.bytes,ready.pos.payload,ready.ix,
    head.2.1.1.2.1,head.2.1.2.2.1.2.1,wide,by omega,by omega⟩

variable (e : Effect s t q msg f)
include layout ready wide e

theorem root (k : Bumps) : ∃ u, BackstopRegister.rootData q.root q.d q.o q.ix k.root t =
    .ok () u ∧ Root t u q msg f k := by
  obtain ⟨l0,l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,l11,l12,l13,
    ⟨_,rk,ro,rf,rs,rd,_⟩,⟨_,pk,po,pf,ps,pd,_⟩,⟨_,ck,co,cf,cs,cd,_⟩,rp,pc,ci⟩ := layout
  have r := preserve e ready.root.payload (.inr (by omega)) (.inr (by omega))
    (.inl (by rw [ready.root.length];omega))
  have dom := preserve e ready.parents.dom.key.bytes (.inl (by rw [width];omega))
    (.inl (by rw [width];omega)) (.inl (by rw [width];omega))
  have own := preserve e ready.parents.o.bytes (.inl (by rw [width];omega))
    (.inl (by rw [width];omega)) (.inl (by rw [width];omega))
  have ix := preserve e ready.ix (.inr (by omega)) (.inr (by omega)) (.inr (by omega))
  have fit := ix.fits
  have line : (q.ix+8).toNat = q.ix.toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  exact BackstopRegisterRoot.written (f:=f) r dom own (part ix 8 4 (by omega)) (by omega)
    (.inr (by omega)) (.inr (by omega)) (.inl (by omega)) k.root

variable (market : 83 ≤ f.m.raw.data.length) (r : Root t u q msg f k)
include market r

theorem positionData : ∃ v, LaneStart.positionData q.root q.m q.pos k.pos u = .ok () v ∧
    Pos u v q msg f k := by
  obtain ⟨l0,l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,l11,l12,l13,
    ⟨_,rk,ro,rf,rs,rd,_⟩,⟨_,pk,po,pf,ps,pd,_⟩,⟨_,ck,co,cf,cs,cd,_⟩,rp,pc,ci⟩ := layout
  have x := preserve e ready.parents.m.bytes (.inl (by omega)) (.inl (by omega)) (.inl (by omega))
  have m := r.keep x (.inr (by omega))
  have a := preserve e ready.rk (.inr (by omega)) (.inr (by omega)) (.inl (by rw [asBytes,width];omega))
  have who := r.keep a (.inr (by rw [asBytes,width];omega))
  have dst := r.keep e.pos (.inl (by omega))
  have fit := m.fits
  have line : (dataPtr q.m+42).toNat = (dataPtr q.m).toNat+42 :=
    u64_add_ofNat_toNat_noWrap (k:=42) (by omega)
  obtain ⟨w,op,y⟩ := BackstopRegisterPosition.written (m:=f.root.raw) (k:=f.m.raw) dst who
    (part m 42 4 (by omega)) market (.inr (by omega)) (.inr (by omega)) k.pos
  exact ⟨w,op,((lengths (msg:=msg) market).resolve_right (by omega)).1,y,
    LaneStartLevel.position _ _ _ _ _ _ _ op⟩

theorem capData (p : Pos u v q msg f k) :
    ∃ w, BackstopRegister.capData q.root q.pos q.cap q.ix k.cap v = .ok () w ∧ Cap v w q msg f k := by
  obtain ⟨l0,l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,l11,l12,l13,
    ⟨_,rk,ro,rf,rs,rd,_⟩,⟨_,pk,po,pf,ps,pd,_⟩,⟨_,ck,co,cf,cs,cd,_⟩,rp,pc,ci⟩ := layout
  have c := preserve e ready.cap.payload (.inr (by omega)) (.inr (by omega)) (.inr (by omega))
  have dst := p.keep (r.keep c (.inl (by omega))) (.inl (by omega))
  have a := preserve e ready.rk (.inr (by omega)) (.inr (by omega)) (.inl (by rw [asBytes,width];omega))
  have b := preserve e ready.pk (.inr (by omega)) (.inr (by omega)) (.inl (by rw [asBytes,width];omega))
  have who := p.keep (r.keep a (.inr (by rw [asBytes,width];omega))) (.inr (by rw [asBytes,width];omega))
  have key := p.keep (r.keep b (.inl (by omega))) (.inr (by rw [asBytes,width];omega))
  have m := part p.write.data 53 4 (by rw [p.len];decide)
  rw [field market] at m
  have a0 := preserve e ready.ix (.inr (by omega)) (.inr (by omega)) (.inr (by omega))
  have ix := p.keep (r.keep a0 (.inl (by omega))) (.inl (by omega))
  have fit := ix.fits
  have line : (dataPtr q.pos+53).toNat = (dataPtr q.pos).toNat+53 :=
    u64_add_ofNat_toNat_noWrap (k:=53) (by have := q.ix.toNat_lt;omega)
  have l20 : (q.ix+20).toNat = q.ix.toNat+20 := u64_add_ofNat_toNat_noWrap (k:=20) (by omega)
  have l28 : (q.ix+28).toNat = q.ix.toNat+28 := u64_add_ofNat_toNat_noWrap (k:=28) (by omega)
  obtain ⟨w,op,y⟩ := BackstopRegisterCapacity.written (f:=f) dst m market who key
    (part ix 20 8 (by omega)) (part ix 28 16 (by omega)) wide (.inr (by omega))
    (.inr (by omega)) (.inr (by omega)) (.inl (by omega)) (.inl (by omega)) k.cap
  exact ⟨w,op,((lengths (msg:=msg) market).resolve_right (by omega)).2,y,
    capLevel _ _ _ _ _ _ _ _ op⟩

end Program.BackstopRegisterWriters
