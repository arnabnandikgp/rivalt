import CancelArrivalFrame

namespace Program.CancelArrivalReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open TickPath (Site)
open TickCell (entry occupied)
open TickHandoff (outsidePage)
open PlacementSite (origin site shard)
open CancelMovementBranch (target)
open BankReleaseMark (Mark)
open CollectSequence (bind refused)
variable {s t u v w : SvmState} {ctx r l cap next : Ptr}
    {rec ip layout raw : Raw} {b : Site} {d : Venue.Tick.Cell} {loc : Bytes}
open CancelArrivalRoute (Record Live accepted stamp log)
open TickRecord (update)
variable {event : Bytes} {n : Nat}
open CancelArrivalStamp (Saved)
open CancelMovementPage (Runtime)
open CancelMovementResult (Receipt)
open CancelMovementVisit (Arrival)
open CollectView (View)
open CollectTable (input)
open AccountView (dataPtr)
variable {a held acc : Ptr} {extra : List Raw} {prior : List Key} {e : Governance.Env} {k : Key}
open CancelArrivalInput (Input point Match)
open CancelMovementResult (Valid)
open CancelMovementPlan (capacity)
open CancelArrivalRule (Allowed Inserted)
variable {g : Nat}
open CancelArrivalFrame (Effect location payload depth)

structure Changed (t u w : SvmState) (ctx r a l : Ptr) (e : Governance.Env) (ip rec layout : Raw)
    (extra : List Raw) (prior : List Key) (g : Nat) : Prop where
  allowed : Allowed e extra ip rec layout
  plan : CancelMovement.plan ctx r a l t = .ok () u
  movement : Receipt t u ctx r ip layout extra prior
  effect : Effect t u w ctx r ip rec layout g
  count : w.readU64 (ctx+24) = u.readU64 (ctx+24)
  mask : w.readU64 (ctx+32) = u.readU64 (ctx+32)
  sequence : w.readU64 (r+108) = word rec 108
  nonce : w.readU64 (r+116) = word rec 116
  deferred : target ip ≠ 1 → g = 0
  live : target ip = 1 → ∃ v k raw acc d,
    CancelMovement.prepare ctx a l t = .ok () v ∧ TickVisit.Selected v ctx extra raw acc ∧
    Match e ip rec layout raw extra k ∧ Arrival u ctx ip layout extra prior k raw ∧
    Live u ctx r l (word layout 56) rec (point ip layout raw acc) ∧
    Inserted e extra ip rec layout raw d ∧ g = d.generation ∧
    CancelArrivalApply.Post u w ctx r (word layout 56) rec (point ip layout raw acc) d

theorem words (out : Effect t u w ctx r ip rec layout g)
    (hi : ctx.toNat+424 ≤ 0x400000000) (size : rec.data.length = 124) :
    w.readU64 (ctx+24) = u.readU64 (ctx+24) ∧ w.readU64 (ctx+32) = u.readU64 (ctx+32) ∧
    w.readU64 (r+108) = word rec 108 ∧ w.readU64 (r+116) = word rec 116 := by
  have a : (ctx+24).toNat = ctx.toNat+24 := u64_add_ofNat_toNat_noWrap (k:=24) (by omega)
  have b : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have width := CancelArrivalFrame.widthOf ip layout g
  have len := TickRecord.size size width
  have keep (i : Nat) (lo : 108 ≤ i) (fit : i+8 ≤ 124) :
      w.readU64 (r+UInt64.ofNat i) = word rec i := by
    rw [OwnerRead.wordAt out.record i (by omega),word,word,update]
    exact congrArg UInt64.ofNat (disjointPut _ _ _ _ _ (by omega) (.inr (by omega)))
  exact ⟨MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => out.lookup j (by omega) (by omega)),
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => out.lookup j (by omega) (by omega)),
    keep 108 (by decide) (by decide),keep 116 (by decide) (by decide)⟩

variable (h : Input s t ctx r a l e ip rec layout held extra prior)
include h

theorem receipt (ok : CancelArrival.run ctx r a l t = .ok () w) :
    ∃ u g, Changed t u w ctx r a l e ip rec layout extra prior g := by
  have allowed := (CancelArrivalRule.decision h).mp ⟨w,ok⟩
  obtain ⟨⟨⟩,u,op,finish⟩ := (bind_ok_iff ..).mp ok
  have motion := CancelMovementResult.receipt h.movement op
  by_cases live : target ip = 1
  · obtain ⟨v,k,raw,acc,prep,picked,hit,arrival,bank⟩ := CancelArrivalInput.selected h op live
    obtain ⟨d,post⟩ := CancelArrivalApply.receipt bank finish
    have out := CancelArrivalFrame.entered h op live bank post
    obtain ⟨count,mask,seq,nonce⟩ := words out h.movement.hi h.size
    have ins : Inserted e extra ip rec layout raw d :=
      (CancelArrivalRule.host motion.valid live).mpr ⟨⟨k,hit⟩,post.allowed⟩
    exact ⟨u,d.generation,allowed,op,motion,out,count,mask,seq,nonce,
      fun no => (no live).elim,fun _ => ⟨v,k,raw,acc,d,prep,picked,hit,arrival,bank,ins,rfl,post⟩⟩
  · have out := CancelArrivalFrame.idle h op live finish
    obtain ⟨count,mask,seq,nonce⟩ := words out h.movement.hi h.size
    exact ⟨u,0,allowed,op,motion,out,count,mask,seq,nonce,fun _ => rfl,fun yes => (live yes).elim⟩

theorem rollback {code : Ptr} (err : CancelArrival.run ctx r a l t = .err code w)
    (original : SvmState) :
    ¬ Allowed e extra ip rec layout ∧
      OwnerReceipt.visible original (CancelArrival.run ctx r a l t) = original := by
  refine ⟨?_,by rw [err];rfl⟩
  intro yes
  obtain ⟨v,op⟩ := (CancelArrivalRule.decision h).mpr yes
  rw [err] at op
  contradiction

end Program.CancelArrivalReceipt
