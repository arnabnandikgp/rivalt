import CollectLogSource
import CollectDistribution

namespace Program.CollectLogFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents EventBuffer FundBuffer CollectLog Portfolio WideMemory CollectLogSource CollectCredit CollectQuote CollectDistribution CollectCharge

/-! The event reads its keys and old position after the charge but
before the copy. Recover them from memory preceding the charge. -/
structure Position (s : SvmState) (ctx slot r l p : Ptr) (m : Raw) (i : Nat)
    (domain account : Key) : Prop where
  layout : Layout ctx r l p
  record : Record s ctx slot p r m i domain account
  keyLo : r.toNat+80 ≤ (s.readU64 (ctx+16)).toNat
  keyHi : (s.readU64 (ctx+16)).toNat+32 ≤ slot.toNat
  endSlot : slot.toNat+(m.data.drop (154+96*i)).length ≤ l.toNat

variable {s t u : SvmState} {ctx slot r l p seq : Ptr} {m : Raw} {i : Nat}
    {domain account : Key} {total paid d : Nat} {f : Custody.State}

theorem keep (pos : Position s ctx slot r l p m i domain account)
    (h : Effect s u ctx r l p seq total paid d f) (j : Ptr)
    (ex : (ctx.toNat ≤ j.toNat ∧ j.toNat < ctx.toNat+24) ∨
      (r.toNat ≤ j.toNat ∧ j.toNat < r.toNat+48) ∨
      (r.toNat+80 ≤ j.toNat ∧ j.toNat < l.toNat) ∨
      (p.toNat ≤ j.toNat ∧ j.toNat < p.toNat+48)) :
    u.mem j = s.mem j := by
  obtain ⟨a,b,c,_⟩ := pos.layout
  obtain ⟨w,first,last⟩ := h.history
  exact (last.keep j (by omega)).trans
    (first.keep j (by omega) (by omega) (by omega) (by omega))

theorem transport {a : Ptr} {xs : Bytes} (im : BytesAt s a xs)
    (same : ∀ j : Ptr, a.toNat ≤ j.toNat → j.toNat < a.toNat + xs.length → t.mem j = s.mem j) :
    BytesAt t a xs := by
  refine ⟨im.fits,?_⟩
  intro k hk
  have fit := im.fits
  have off : (a+UInt64.ofNat k).toNat = a.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
  rw [same _ (by omega) (by omega),im.data]

theorem record (pos : Position s ctx slot r l p m i domain account)
    (h : Effect s u ctx r l p seq total paid d f) :
    Record u ctx slot p r m i domain account := by
  obtain ⟨a,b,c,e⟩ := pos.layout
  obtain ⟨k,own,src,size,lo,_,_,_,space⟩ := pos.record
  have x : (ctx+16).toNat = ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have y : (p+10).toNat = p.toNat+10 := u64_add_ofNat_toNat_noWrap (k := 10) (by omega)
  have ptr : u.readU64 (ctx+16) = s.readU64 (ctx+16) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => keep pos h j (.inl (by omega)))
  have a1 := pos.keyLo
  have a2 := pos.keyHi
  have a3 := pos.endSlot
  refine ⟨transport k ?_,?_,⟨transport src.image ?_,by rw [h.level];exact src.above⟩,size,
    by rw [h.level];exact lo,a,by omega,e,by rw [h.level];exact space⟩
  · intro j ge lt
    rw [asBytes,width] at lt
    exact keep pos h j (.inr (.inr (.inr (by omega))))
  · rw [ptr]
    refine ⟨transport own.image ?_,by rw [h.level];exact own.above⟩
    intro j ge lt
    rw [asBytes,width] at lt
    exact keep pos h j (.inr (.inr (.inl (by omega))))
  · intro j ge lt
    exact keep pos h j (.inr (.inr (.inl (by omega))))

theorem checkpoint (pos : Position s ctx slot r l p m i domain account)
    (h : Effect s u ctx r l p seq total paid d f) : value u r = value s r := by
  obtain ⟨a,b,c,e⟩ := pos.layout
  exact WideMemory.unchanged (by unfold Fits;omega)
    (fun j ge lt => keep pos h j (.inr (.inl (by omega))))

end Program.CollectLogFrame
