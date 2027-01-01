import SweepFeesMath
import SweepFeesWire

namespace Program.SweepFeesPending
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

structure SlotsAt (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  c0 : BytesAt s (dataPtr q.c0) b.c0.raw.data
  c1 : BytesAt s (dataPtr q.c1) b.c1.raw.data
  c2 : BytesAt s (dataPtr q.c2) b.c2.raw.data
  c3 : BytesAt s (dataPtr q.c3) b.c3.raw.data

def pending (q : Slots) := SweepFees.pending q.c0 q.c1 q.c2 q.c3

theorem sum {a y : Ptr} :
    SweepFees.add a y s = .ok n t ↔ a.toNat+y.toNat < 2^64 ∧ n = a+y ∧ t = s := by
  rw [SweepFeesMath.sum]
  split <;> simp [*,eq_comm]

theorem four {a c d e : Ptr} :
    (do
      let x ← SweepFees.add a c
      let y ← SweepFees.add x d
      SweepFees.add y e : SolanaM Ptr) s = .ok n t ↔
    n.toNat = a.toNat+c.toNat+d.toNat+e.toNat ∧ t = s := by
  simp only [bind_ok_iff,sum]
  constructor
  · rintro ⟨_,_,⟨ac,rfl,rfl⟩,_,_,⟨acd,rfl,rfl⟩,lt,rfl,rfl⟩
    rw [plus lt,plus acd,plus ac]
    exact ⟨rfl,rfl⟩
  · rintro ⟨same,rfl⟩
    have fit := n.toNat_lt
    have ac := plus (x:=a) (y:=c) (by omega)
    have acd := plus (x:=a+c) (y:=d) (by omega)
    have last := plus (x:=a+c+d) (y:=e) (by omega)
    exact ⟨_,_,⟨by omega,rfl,rfl⟩,_,_,⟨by omega,rfl,rfl⟩,
      by omega,UInt64.toNat_inj.mp (by omega),rfl⟩

theorem counted (h : SlotsAt s q b) (keys : SweepFeesRule.set rt b) :
    pending q s = .ok n t ↔ n.toNat = atoms b ∧ t = s := by
  obtain ⟨v0,v1,v2,v3⟩ := keys
  have a0 := v0.2.2.2.1
  have a1 := v1.2.2.2.1
  have a2 := v2.2.2.2.1
  have a3 := v3.2.2.2.1
  have act : pending q s = (do
      let x ← SweepFees.add (word b.c0.raw 43) (word b.c1.raw 43)
      let y ← SweepFees.add x (word b.c2.raw 43)
      SweepFees.add y (word b.c3.raw 43) : SolanaM Ptr) s := by
    have val (d : Ptr) (r : Raw) (im : BytesAt s d r.data) (len : r.data.length = 59) :
        s.readU64 (d+43) = word r 43 := OwnerRead.wordAt im 43 (by omega)
    have x := val _ _ h.c0 a0
    have y := val _ _ h.c1 a1
    have z := val _ _ h.c2 a2
    have w := val _ _ h.c3 a3
    simp only [pending,SweepFees.pending,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,x,y,
      SweepFeesMath.sum]
    by_cases left : (word b.c0.raw 43).toNat+(word b.c1.raw 43).toNat < 2^64
    · simp only [left,ite_true,z]
      by_cases mid : (word b.c0.raw 43+word b.c1.raw 43).toNat+(word b.c2.raw 43).toNat < 2^64
      · simp only [mid,ite_true,w]
      · simp only [mid,ite_false]
    · simp only [left,ite_false]
  rw [act,four,wordNat,wordNat,wordNat,wordNat]

theorem possible (h : SlotsAt s q b) (keys : SweepFeesRule.set rt b) (ok : before b) :
    pending q s = .ok (UInt64.ofNat (atoms b)) s := by
  have fit : atoms b < 2^64 := by unfold before cap at ok;omega
  exact (counted h keys).mpr ⟨by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit],rfl⟩

end Program.SweepFeesPending
