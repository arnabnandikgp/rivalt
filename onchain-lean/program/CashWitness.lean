import CashReload
import CashFlat

namespace Program.CashWitness
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded OwnerProof CashRoute

/-! The choice of path comes from the serialized margin. Once the
session is clear, an unused witness refuses even on a full slot list. -/
variable {p : Slots} {s : SvmState} {a : Raw}

theorem portfolioClear (h : MarginImage s (AccountView.dataPtr p.m) a)
    (empty : CashDecoded.Clear a) (n count : Ptr) :
    portfolio p n count s = SolanaM.require (count == 9) 6000 s := by
  have session := empty.2.1
  rw [Nat.mul_comm] at session
  have flat := CashFlat.decision h session
  rw [(CashFlat.clear a).mpr empty] at flat
  have sess := h.session.trans session
  simp only [portfolio,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,loadU64,rawLoadU64,
    UInt64.mul_comm _ 96,sess,beq_self_eq_true,show ∀ t, SolanaM.require true 6042 t = .ok () t from fun _ => rfl,
    flat,show CashFlat.flag true = 1 by rfl,ite_true]

theorem clearCount {n count : Ptr} (h : MarginImage s (AccountView.dataPtr p.m) a)
    (empty : CashDecoded.Clear a) (extra : count ≠ 9) :
    portfolio p n count s = .err 6000 s := by
  rw [portfolioClear h empty]
  simp [SolanaM.require,extra]
  rfl

def Direct (a : Raw) (w : Bool) := w = true → CashDecoded.Clear a

theorem direct {t : SvmState} {w : Bool} (h : MarginImage s (AccountView.dataPtr p.m) a)
    (empty : Direct a w) (n : Ptr) :
    (if w then portfolio p n 9 else SolanaM.require ((9:Ptr) == 9) 6000) s = .ok () t ↔ t = s := by
  cases w
  · exact ⟨fun k => by cases k;rfl,by rintro rfl;rfl⟩
  · rw [ite_eq_left rfl,portfolioClear h (empty rfl)]
    exact ⟨fun k => by cases k;rfl,by rintro rfl;rfl⟩

def choose (p : Slots) (n count : Ptr) (w : Bool) :=
  if w then portfolio p n count else SolanaM.require (count == 9) 6000

theorem split (p : Slots) (n count : Ptr) (w : Bool) :
    CashRoute.execute p n count w = (do
      inspect p
      choose p n count w
      scalar p n w : SolanaM Unit) := by
  cases w <;> rfl

theorem profile {n count : Ptr} {w : Bool} (h : MarginImage s (AccountView.dataPtr p.m) a)
    (empty : Direct a w) :
    choose p n count w s = SolanaM.require (count == 9) 6000 s := by
  cases w
  · rfl
  · exact portfolioClear h (empty rfl) n count

theorem extra {i : Ptr} {xs : List SerializedAccSpec} {ix : Bytes} {w : Bool}
    (hv : ValidSerializedInput s i xs 16) (count : 9 < xs.length ∧ xs.length ≤ 73)
    (req : CashDecoded.request ix w) (im : BytesAt s (OwnerPair.message i xs) ix)
    (ps : slots i xs = p) (empty : Direct a w) {t : SvmState}
    (ok : inspect p s = .ok () t) (h : MarginImage t (AccountView.dataPtr p.m) a) :
    Cash.entry i s = .err 6000 t := by
  have ne : UInt64.ofNat xs.length ≠ 9 := by
    rw [Ne,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega : xs.length < 2^64)]
    exact Nat.ne_of_gt count.1
  rw [route hv (by omega) req im,ps,split]
  simp only [Bind.bind,SolanaM.bind,ok,profile h empty,SolanaM.require,beq_iff_eq,ne,ite_false]
  rfl

end Program.CashWitness
