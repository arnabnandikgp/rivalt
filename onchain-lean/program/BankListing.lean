import BankAttach

namespace Program.BankListing
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire OwnerAdmission OwnerEntry
variable {s t : SvmState} {p len : Ptr} {a b d : SerializedAccSpec}
    {r : Runtime} {xs : List SerializedAccSpec} {i : Nat}

open BankTriple (owner margin)
open BankAttach
variable {o m c x : Raw}

theorem initialized (spec : OwnerContract.Attached r o m c ([o,x,c],[])) :
    OwnerProfile.Initialized r o m c := by
  obtain ⟨⟨active,_,prog,_,_,tag,_,_,_,addr,_⟩,_⟩ := spec
  obtain ⟨sig,w,ours,_,header,_,_,count,owned,base⟩ := active
  exact ⟨sig,w,ours,header,owned,base,count,prog,tag,addr⟩

theorem unchanged {q : Ptr} {data : Bytes} (im : BytesAt s q data)
    (above : s.stackSp.toNat ≤ p.toNat) (sep : p.toNat+1698 ≤ q.toNat)
    (eff : OwnerOutput.Effects s t p x) : BytesAt t q data := by
  refine ⟨im.fits,?_⟩
  intro i hi
  have := im.fits
  have pos : (q+UInt64.ofNat i).toNat = q.toNat+i :=
    u64_add_ofNat_toNat_noWrap (by omega)
  rw [eff.2 _ (by omega) (by unfold inSpanNat;omega),im.data]

variable (h : Request s p a b d len r)
    (op : Owner.entry p s = .ok () t)
include h op

theorem images (spec : OwnerContract.Attached r (owner s p a b d) (margin s p a b d)
    (market s p a b d) ([owner s p a b d,x,market s p a b d],[]))
    (eff : OwnerOutput.Effects s t (parent p [a,b,d]) x) :
    BankStable.Preserved s t p a b d len ∧ margin t p a b d = x ∧
      market t p a b d = market s p a b d ∧ OwnerEvents.traceOf t = OwnerEvents.traceOf s := by
  have check := OwnerProfile.receipt (link h) (initialized spec) ⟨s.slot.toNat,s.unixTimestamp.toBitVec.toInt⟩
  rw [op] at check
  have trace : OwnerEvents.traceOf t = OwnerEvents.traceOf s := check.1
  have v := BankTriple.view h.input
  have rule : OwnerContract.Contract r ⟨s.slot.toNat,s.unixTimestamp.toBitVec.toInt⟩ OwnerErrors.ix
      [owner s p a b d,margin s p a b d,market s p a b d] ([owner s p a b d,x,market s p a b d],[]) :=
    .inl ⟨rfl,spec⟩
  obtain ⟨left,right⟩ := BankWidth.outputs rule
  have len := left.1.trans v.first.size
  have full : OwnerTriple.Effects s t (parent p [a,b,d]) (OwnerThree.second p [a,b,d]) x
      (market s p a b d) [] :=
    ⟨eff.1,unchanged v.child v.first.aboveM v.apart eff,
      fun j high no _ => eff.2 j high (by rw [len] at no;exact no),
      by rw [OwnerTriple.noneLogged];exact trace⟩
  obtain ⟨stable,ma,listed⟩ := BankTripleReceipt.frame h.input left right full
  exact ⟨stable,ma,listed,trace⟩

end Program.BankListing
