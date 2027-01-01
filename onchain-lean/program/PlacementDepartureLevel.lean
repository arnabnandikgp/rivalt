import PlacementDepartureInput
import CollectLogLevel

namespace Program.PlacementDepartureLevel
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectLogLevel (Stable copy)
open TickPath (Site)
variable {s t : SvmState} {ctx r m next : Ptr} {a : Site} {rec loc : Bytes}

theorem idle (ok : PlaceExit.movement r next s = .ok () t) :
    t.stackSp = s.stackSp-112 := by
  rw [PlaceExit.movement,bind_ok_iff] at ok
  obtain ⟨b,v,alloc,run⟩ := ok
  cases alloc
  suffices depth : ∀ {f : SolanaM Unit} {v : SvmState}, Stable f →
      f v = .ok () t → t.stackSp = v.stackSp by
    refine depth ?_ run
    iterate 3
      refine CollectLogLevel.bind (by intro _ _ _ h;cases h;rfl) ?_
      intro _
    iterate 3
      refine CollectLogLevel.bind (copy _ _ _) ?_
      intro _
    iterate 2
      refine CollectLogLevel.bind (by intro _ _ _ h;cases h;rfl) ?_
      intro _
    intro _ _ _ h
    cases h
    rfl
  exact fun stable pass => stable _ _ _ pass

theorem active (ok : PlacementDeparture.emit r m next s = .ok () t) :
    t.stackSp = s.stackSp-184 := by
  rw [PlacementDeparture.emit,bind_ok_iff] at ok
  obtain ⟨b,v,alloc,run⟩ := ok
  cases alloc
  suffices depth : ∀ {f : SolanaM Unit} {v : SvmState}, Stable f →
      f v = .ok () t → t.stackSp = v.stackSp by
    refine depth ?_ run
    iterate 3
      refine CollectLogLevel.bind (by intro _ _ _ h;cases h;rfl) ?_
      intro _
    iterate 3
      refine CollectLogLevel.bind (copy _ _ _) ?_
      intro _
    refine CollectLogLevel.bind (by intro _ _ _ h;cases h;rfl) ?_
    intro _
    refine CollectLogLevel.bind (copy _ _ _) ?_
    intro _
    refine CollectLogLevel.bind (by intro _ _ _ h;cases h;rfl) ?_
    intro _
    intro _ _ _ h
    cases h
    rfl
  exact fun stable pass => stable _ _ _ pass

theorem movement (h : DepartureRoute.Input s ctx r a rec loc)
    (ok : PlacementDeparture.movement ctx r next s = .ok () t) :
    t.stackSp.toNat+408 = s.stackSp.toNat := by
  rw [DepartureRoute.route h] at ok
  obtain ⟨_,v,op,log⟩ := (bind_ok_iff ..).mp ok
  obtain ⟨_,_,post⟩ := TickDeparture.receipt h.old op
  have lev := post.level
  have room := h.space
  rw [active log,u64_sub_toNat_noWrap (by change 184 ≤ v.stackSp.toNat;omega),
    show (184:Ptr).toNat = 184 by rfl]
  omega

end Program.PlacementDepartureLevel
