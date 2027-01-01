import SweepFeesBuffer

namespace Program.SweepFeesFolded
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open SweepFeesMath (plus minus before able)
open LaneEndSigns (wordNat)
open SweepFeesClassify (Balances widths)
open FundBuffer (Prefix Source headerBytes)
open EventBuffer (descriptor)
open Governance (field asBytes)
open CollectSequence (bind)
open SweepFeesBuffer (constant octet prior)
open CollectLogLevel (Stable copy)

def sent (b : Bundle) (n : Ptr) :=
  if n == 0 then (0:Ptr) else (n+(byte b.f.raw 60).toUInt64)/4

def residue (b : Bundle) (n : Ptr) :=
  if n == 0 then byte b.f.raw 60 else ((n+(byte b.f.raw 60).toUInt64)%4).toUInt8

def payload (b : Bundle) (n : Ptr) :=
  encode 8 0x0bc4284d0d8079ef ++ [7] ++ field b.m.raw 42 4 ++ asBytes b.d.raw.account.key ++
    encode 8 n.toNat ++ [byte b.f.raw 60,residue b n] ++
    encode 8 (n-sent b n).toNat ++ encode 8 (sent b n).toNat

theorem exactEvent (eq : n.toNat = atoms b) (ok : accounting b) :
    payload b n = folded b := by
  have split := SweepFeesMath.split eq (by have := SweepFeesMath.fit ok;omega) ok.2.2.1
  have small := ok.2.2.1
  have n1 : (sent b n).toNat = share b ∧ (n-sent b n).toNat = retained b ∧
      residue b n = UInt8.ofNat (fraction b) := by
    by_cases z : n = 0
    · have empty : atoms b = 0 := by rw [←eq,z];rfl
      have r : fraction b = carry b := by rw [fraction,units,empty,Nat.zero_add,Nat.mod_eq_of_lt small]
      have sh : share b = 0 := by rw [share,units,empty,Nat.zero_add,Nat.div_eq_of_lt small]
      simp [sent,residue,z,retained,empty,r,sh,carry]
    · simp only [sent,residue,beq_iff_eq,z,ite_false]
      exact ⟨split.insurance,split.withholding,split.residue⟩
  rw [payload,eq,n1.1,n1.2.1,n1.2.2]
  rfl

structure Sources (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  domain : Source s (keyPtr q.d) (asBytes b.d.raw.account.key)
  market : Source s (dataPtr q.m) b.m.raw.data
  fees : Source s (dataPtr q.f) b.f.raw.data

def emit (q : Slots) (n : Ptr) := SweepFees.folded q.d q.m (dataPtr q.f) n

theorem parts (q : Slots) (n : Ptr) :
    emit q n = (do
      let p ← FundBuffer.header 88 71 0x0bc4284d0d8079ef
      memcpy (p+16+9) (dataPtr q.m+42) 4
      memcpy (p+16+13) (keyPtr q.d) 32
      storeU64 (p+16) 45 n
      let old ← loadU8 (dataPtr q.f) 60
      storeU8 (p+16) 53 old
      let total := n+old.toUInt64
      let ins := if n == 0 then 0 else total/4
      storeU8 (p+16) 54 (if n == 0 then old else (total%4).toUInt8)
      storeU64 (p+16) 55 (n-ins)
      storeU64 (p+16) 63 ins
      sysLogData p 1) := by
  simp only [emit,SweepFees.folded,FundBuffer.header,Owner.seed,UInt64.zero_add,GovernRole.assoc,CreateInvoke.pureBind]

theorem level (ok : emit q n s = .ok () t) :
    t.stackSp = s.stackSp-88 := by
  rw [parts,bind_ok_iff] at ok
  obtain ⟨p,v,alloc,run⟩ := ok
  rw [←SweepFeesBuffer.headerDepth alloc]
  suffices depth : ∀ {f : SolanaM Unit} {v : SvmState}, Stable f →
      f v = .ok () t → t.stackSp = v.stackSp by
    refine depth ?_ run
    iterate 2
      refine CollectLogLevel.bind (copy _ _ _) ?_
      intro _
    iterate 6
      refine CollectLogLevel.bind (by intro _ _ _ h;cases h;rfl) ?_
      intro _
    intro _ _ _ h
    cases h
    rfl
  exact fun stable pass => stable _ _ _ pass

theorem logged (head : header rt b) (src : Sources s q b) (n : Ptr)
    (room : 88 ≤ s.stackSp.toNat) :
    ∃ t, emit q n s = .ok () t ∧ GovernEmit.Emits s t (payload b n) := by
  have wide : 83 ≤ b.m.raw.data.length := head.1.2.1.2.2.1
  obtain ⟨_,fw,_,_,_⟩ := widths head
  obtain ⟨t,op,h⟩ := FundBuffer.startHeader s 88 71 0x0bc4284d0d8079ef
    (by decide) (by decide) room
  obtain ⟨_,o1,a⟩ := h.field src.market 42 4 (by omega)
  obtain ⟨_,o2,c⟩ := a.copy src.domain 32 (width ..)
  obtain ⟨u,o3,d⟩ := constant c n
  have old : loadU8 (dataPtr q.f) 60 u = .ok (byte b.f.raw 60) u := by
    simp only [loadU8,rawLoadU8,SvmState.readU8,prior d src.fees fw]
  obtain ⟨_,o4,e⟩ := octet d (byte b.f.raw 60)
  obtain ⟨_,o5,f⟩ := octet e (residue b n)
  obtain ⟨_,o6,g⟩ := constant f (n-sent b n)
  obtain ⟨z,o7,i⟩ := constant g (sent b n)
  let p := s.stackSp-88
  have final : EventBuffer.Sized 88 s z p (descriptor p 71 ++ payload b n) := by
    have bytes := i.frame
    simp only [headerBytes,payload,field,List.append_assoc,List.cons_append,List.nil_append] at bytes ⊢
    exact bytes
  have size : (payload b n).length = 71 := by
    simp only [payload,width,field,asBytes,List.length_append,List.length_drop,List.length_take,
      List.length_cons,List.length_nil]
    omega
  have done := EventBuffer.finishAt 71 (by decide) final size
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.trace,final.keeps⟩
  rw [parts,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  rw [bind old]
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o6,?_⟩
  exact (bind_ok_iff ..).mpr ⟨(),_,o7,done⟩

end Program.SweepFeesFolded
