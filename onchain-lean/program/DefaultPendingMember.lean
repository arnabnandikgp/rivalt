import DefaultPendingWitness
import AdlPermitGeneration

namespace Program.DefaultPendingMember
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)

open TickLocationImage (locationBytes)
open GovernInput (Frame below keyAfter)
open CollectSequence (bind)
open GovernCheck (Spec)
open AdlPermitExposure
open Venue.Release (leg)
variable {s t u v : SvmState} {pid r m a p l : Ptr} {rec raw ip layout : Raw}
    {rt : Runtime} {n : Nat}
open AdlPermitPrefix (cut)
open AdlPermitGuard (Data Approved Built valid)

def build (p l : Ptr) : SolanaM Unit := do
  let d ← stackAlloc 88
  DefaultPendingWitness.active d p l

theorem calculation (s : SvmState) (d p l : Ptr) :
    DefaultPendingWitness.active d p l s =
    TickMemberLive.live d p (p+81) (s.readU64 (p+57)) (s.readU64 (p+45))
      (s.readU64 (p+149)) (s.readU64 (l+46)) s := by
  rw [DefaultPendingWitness.active,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
    bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),TickMemberRoute.calculation]

theorem buildStep (h : Data s p l r ip layout rec) (room : 184 ≤ s.stackSp.toNat)
    (ok : Approved ip) (active : (leg ip).q ≠ 0) :
    Spec s (build p l s) 184 (valid ip layout) ∧
    (∀ t, build p l s = .ok () t → Built s t ip layout) := by
  let d := s.stackSp-88
  let a := {s with stackSp:=d}
  have delta : d.toNat+88 = s.stackSp.toNat := TickBacking.stack s 88 (by omega)
  have low := h.srcAbove
  have srcLen := h.srcLen
  have idxLen := h.idxLen
  have fr : Frame s a 88 := ⟨delta,fun _ _ => rfl,rfl⟩
  have src : AdlPermitMember.Source a d p (cut ip 157) :=
    ⟨AdlPermitPrefix.bytes (OwnerScratch.keepInput h.src low (below fr)) 157,AdlPermitPrefix.length srcLen,
     by rw [AdlPermitPrefix.position];exact ok.1,by change 96 ≤ d.toNat;omega,Nat.le_refl _,by omega⟩
  have money : a.readU64 (p+45) = word ip 45 := OwnerRead.wordAt h.src 45 (by omega)
  have width : a.readU64 (l+46) = word layout 46 := OwnerRead.wordAt h.index 46 (by omega)
  have fraction : a.readU64 (p+149) = word ip 149 := OwnerRead.wordAt h.src 149 (by omega)
  have cash := (TickMemberFunds.exact ..).mp ok.2
  have qty := (LaneCashMemberWords.qty _ src.size src.data).1
  rw [AdlPermitPrefix.position] at qty
  obtain ⟨sep,words⟩ := AdlPermitMember.words src
  rw [AdlPermitPrefix.position] at words
  have sp : TickMemberFunds.Room a d := ⟨src.room,src.low,by have := s.stackSp.toNat_lt;omega⟩
  have limits := LaneCashFields.priorBound ok.1
  have result (size : 0 < (word layout 46).toNat ∧ (word layout 46).toNat ≤ 10^15) :=
    TickMemberLive.decision sp sep words cash qty
      (show TickMemberLive.Live (leg ip) (word layout 46) from ⟨⟨by omega,limits.2⟩,size,limits.1⟩)
  have op : build p l s =
      TickMemberLive.live d p (p+81) (a.readU64 (p+57)) (word ip 45) (word ip 149)
        (word layout 46) a := by
    rw [build,bind (show stackAlloc 88 s = .ok d a by rfl),calculation,money,fraction,width]
  have built (t : SvmState) (run : build p l s = .ok () t) : valid ip layout ∧ Built s t ip layout := by
    rw [op] at run
    have size := PlacementMemberWidth.liveWidth run
    obtain ⟨pass,reject⟩ := result size
    have fit : TickLocate.valid (loc ip layout) := by
      apply Classical.byContradiction
      intro bad
      obtain ⟨u,fail⟩ := reject bad
      rw [run] at fail
      contradiction
    obtain ⟨u,ok,out⟩ := pass fit
    rw [run] at ok
    cases ok
    have level : t.stackSp.toNat+96 = d.toNat := out.frame.level
    exact ⟨⟨UInt64.lt_iff_toNat_lt.mpr size.1,size.2,fit⟩,
      ⟨by omega,fun j _ => out.frame.keep j (by change d.toNat ≤ _;omega) (by omega),out.frame.quiet⟩,
      out.data,out.loc,(TickDelta.bounds active limits.2 limits.1 cash).1⟩
  refine ⟨⟨⟨fun ⟨t,run⟩ => (built t run).1,?_⟩,fun t run => (built t run).2.frame⟩,
    fun t run => (built t run).2⟩
  rintro ⟨nz,hi,fit⟩
  obtain ⟨t,run,_⟩ := (result ⟨UInt64.lt_iff_toNat_lt.mp nz,hi⟩).1 fit
  exact ⟨t,op.trans run⟩

end Program.DefaultPendingMember
