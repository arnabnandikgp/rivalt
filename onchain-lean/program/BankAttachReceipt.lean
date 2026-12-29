import BankListing

namespace Program.BankAttachReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire OwnerAdmission OwnerEntry
variable {s t : SvmState} {p len : Ptr} {a b d : SerializedAccSpec}
    {r : Runtime} {xs : List SerializedAccSpec} {i : Nat}

open BankTriple (owner margin)
open BankAttach
open Venue.AttachmentRisk

variable (h : Request s p a b d len r)
include h

theorem committed (op : Owner.entry p s = .ok () t) :
    let original := margin s p a b d
    let out := margin t p a b d
    BankStable.Preserved s t p a b d len ∧
    market t p a b d = market s p a b d ∧
    OwnerEvents.traceOf t = OwnerEvents.traceOf s ∧
    OwnerContract.Attached r (owner s p a b d) original (market s p a b d)
      ([owner t p a b d,out,market t p a b d],[]) ∧
    ∀ book : Book,
      Portfolio.capacity (word out 83).toNat (word out 91).toNat (rows book out) =
        Portfolio.capacity (word original 83).toNat (word original 91).toNat (rows book original) ∧
      ∀ mid, total book out mid lots = total book original mid lots ∧
        total book out mid marked = total book original mid marked ∧
        total book out mid contribution = total book original mid contribution := by
  obtain ⟨out,spec,eff⟩ := OwnerAdmission.acceptedImage (link h) op
  obtain ⟨post,left,right,trace⟩ := BankListing.images h op spec eff
  refine ⟨post,right,trace,?_⟩
  rw [post.owner,left,right]
  exact ⟨spec,fun book => Venue.AttachmentRisk.unchanged book h.sorted spec⟩

theorem refused :
    (¬ ∃ out, OwnerContract.Attached r (owner s p a b d) (margin s p a b d)
      (market s p a b d) ([owner s p a b d,out,market s p a b d],[])) ↔
    ∃ code scratch, Owner.entry p s = .err code scratch ∧ OwnerReceipt.visible s (Owner.entry p s) = s := by
  rw [← OwnerAdmission.refused (link h)]
  constructor
  · rintro ⟨code,u,err⟩
    exact ⟨code,u,err,by rw [err];rfl⟩
  · rintro ⟨code,u,err,_⟩
    exact ⟨code,u,err⟩

theorem diagnostic {code : Ptr}
    (init : OwnerProfile.Initialized r (owner s p a b d) (margin s p a b d) (market s p a b d))
    (err : Owner.entry p s = .err code t) :
    OwnerFault.first (OwnerFault.checks r ⟨s.slot.toNat,s.unixTimestamp.toBitVec.toInt⟩
      ((message s p [a,b,d] len).take 8) [owner s p a b d,margin s p a b d,market s p a b d]) =
        some (.custom code.toNat) ∧ OwnerEvents.traceOf t = OwnerEvents.traceOf s := by
  have full := OwnerProfile.receipt (link h) init ⟨s.slot.toNat,s.unixTimestamp.toBitVec.toInt⟩
  rw [err] at full
  rw [h.tag]
  exact ⟨full.2.1.symm,full.1⟩

end Program.BankAttachReceipt
