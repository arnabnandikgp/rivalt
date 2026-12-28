import BankShape

namespace Program.BankSelector
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

/-! Reject all other lengths and tags in the two-account Lean entry.
This is a statement about the Lean decoder only. -/
def supported (len : Ptr) (ix : Bytes) :=
  (len = 8 ∧ ix = OwnerRetire.closeTag) ∨ (len = 49 ∧ ix.take 8 = OwnerGrant.tag)

theorem tags {q : Ptr} {data : Bytes} (image : BytesAt s p data)
    (size : data.length = len.toNat)
    (op : OwnerPair.select q p len s = .ok () t) : supported len data := by
  by_cases grant : len = 49
  · subst len
    right
    refine ⟨rfl,?_⟩
    have eq : s.readU64 p = 0xb580eb6c4c2e1ef2 := by
      apply Classical.byContradiction
      intro bad
      simp [OwnerPair.select,Bind.bind,SolanaM.bind,Owner.check,SolanaM.require,SolanaM.fail,loadU64,rawLoadU64,bad] at op
    exact (AccountImage.tagEq image (by rw [size];decide) _).mp eq
  by_cases retire : len = 8
  · subst len
    left
    refine ⟨rfl,?_⟩
    have eq : s.readU64 p = 0x65c98451b3bd65eb := by
      apply Classical.byContradiction
      intro bad
      simp [OwnerPair.select,Bind.bind,SolanaM.bind,Owner.check,SolanaM.require,SolanaM.pure,SolanaM.fail,loadU64,rawLoadU64,bad] at op
    have tag := (AccountImage.tagEq image (by rw [size];decide) _).mp eq
    rw [List.take_of_length_le (by rw [size];decide)] at tag
    exact tag
  simp [OwnerPair.select,Bind.bind,SolanaM.bind,Owner.check,SolanaM.require,SolanaM.fail,grant,retire] at op

theorem selected (h : Invocation s p a d len r) (op : Owner.entry p s = .ok () t) :
    supported len (message s p [a,d] len) := by
  have link := (inputs h).1
  obtain ⟨u,ready,step⟩ := OwnerPair.prepared link (OwnerPairSpec.initialized link op)
  rw [step] at op
  split at op
  · exact tags ready.ix link.length op
  · contradiction

end Program.BankSelector
