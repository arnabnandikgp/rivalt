import PlacementDraftBounds

namespace Program.PlacementDraftRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Frame Layout)
open PlacementClaim (Fields)
open PlacementCostModel (signed)
open PlacementDraftBounds (Request)
open PlacementDraft (post)
open PlacementPreview (proposed)
open Portfolio (Row quantum)
open WideMemory (value)
open WideDivide (pack)
open CollectSequence (bind)
open Rivalt.Risk (Leg)
variable {s t : SvmState} {p slot a q lots m : Ptr} {x : Row} {qty : Int} {buy : Bool}

theorem read (p : Ptr) (l : Leg) (bounds : PlacementDraftBounds.Fits l)
    (size : (t.readU64 (p+8)).toBitVec.toInt = l.q)
    (basis : value t (p+16) = pack l.basis)
    (checkpoint : value t (p+32) = pack l.checkpoint)
    (trading : value t (p+48) = pack l.trading)
    (funding : value t (p+64) = pack l.funding) :
    CollectLeg.leg t (p+4) = l := by
  simp only [CollectLeg.leg,UInt64.add_assoc,show (4:Ptr)+4 = 8 by rfl,
    show (4:Ptr)+12 = 16 by rfl,show (4:Ptr)+28 = 32 by rfl,
    show (4:Ptr)+44 = 48 by rfl,show (4:Ptr)+60 = 64 by rfl,
    size,basis,trading,funding,checkpoint,FundSigned.representable _ bounds.basis,
    FundSigned.representable _ bounds.checkpoint,FundSigned.representable _ bounds.trading,
    FundSigned.representable _ bounds.funding]

theorem run (h : Space p) (layout : Layout p slot a) (f : Fields s slot a x)
    (req : Request x qty m.toNat) (old : q.toBitVec.toInt = x.leg.q)
    (size : signed lots.toNat buy = qty) :
    ∃ t, PlacementDraft.build p slot a q lots m buy s = .ok () t ∧ Frame s t p ∧
      t.readU64 (p+8) = post q lots buy ∧
      CollectLeg.leg t (p+4) = (proposed x qty ((m.toNat : Int)*quantum)).leg := by
  have valid := (PlacementPreview.soundIff.mp req.valid).1
  have count := (PlacementDraftSize.direction size req.live).1
  have result := PlacementDraftSize.result q lots buy (by rw [old];exact ((CollectLeg.valid _).mp valid).1)
    (by rw [count];exact req.lots)
  rw [old,size] at result
  obtain ⟨u,a1,changed,cost,trade⟩ := PlacementDraftTrade.run h layout f valid old size req.live m
  obtain ⟨v,a2,funded⟩ := PlacementDraftFund.run h layout (changed.fields layout f) old
    (post q lots buy)
  obtain ⟨a3,stored⟩ := WideMemory.set v p 0 (post q lots buy) (h.fit 0)
  let t := WideMemory.put v p 0 (post q lots buy)
  have storedQ : t.readU64 (p+8) = post q lots buy := by
    unfold t
    rw [WideMemory.put,SvmState.readU64_writeU64_same]
  refine ⟨t,?_,(changed.thenDo funded.frame).thenDo (h.step 0 stored),storedQ,?_⟩
  · rw [PlacementDraft.build,bind a1,bind a2];exact a3
  · have marked := funded.new
    rw [result] at marked
    exact read p _ (PlacementDraftBounds.fit req) (by rw [storedQ,result];rfl)
      ((stored.other (h.fit 1) (h.sep 0 1)).trans (funded.cost.trans cost))
      ((stored.other (h.fit 2) (h.sep 0 2)).trans marked)
      ((stored.other (h.fit 3) (h.sep 0 3)).trans (funded.gain.trans trade))
      ((stored.other (h.fit 4) (h.sep 0 4)).trans funded.fund)

end Program.PlacementDraftRead
