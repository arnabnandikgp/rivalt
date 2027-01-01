import AdlPermitRemainder

namespace Program.AdlPermitResidual
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)

open WideMemory TickCell
open WideDivide (pack)
open FundSigned (signed)
open TickMemberActive (Fields)
open Venue.Tick (Cell Member)
open TickDelta (Limits)
open CollectSequence (bind)
open AdlPermitExposure (removable subtract)
variable {s t u v : SvmState} {d p m w : Ptr} {x : Member} {c : Cell}
open AdlPermitRemainder
open TickCellGuard (direction)
open GovernInput (Frame)
open GovernCheck (Spec)
open AdlPermitDifference (Image allowed)

theorem checked (room : TickCell.Room s d 64) (m w : Ptr) :
    ∃ t, Frame s t 64 ∧ ∀ u, post d m s = .ok () u ↔
      Venue.Tick.consistent (cell s d w) = true ∧ direction (cell s d w) (signed (value s (m+27))) ∧
      Venue.Tick.envelope (cell s d w) = true ∧ u = t := by
  obtain ⟨t,fr,limit⟩ := TickEnvelope.check room w
  refine ⟨t,fr,?_⟩
  intro u
  constructor
  · intro op
    obtain ⟨⟨⟩,v,c,rest⟩ := (bind_ok_iff ..).mp op
    obtain ⟨h,dir,rfl⟩ := (TickCellGuard.consistent s v d m w).mp c
    obtain ⟨res,j,e,out⟩ := (bind_ok_iff ..).mp rest
    obtain ⟨env,_,rfl⟩ := (limit res j).mp e
    exact ⟨h,dir,env,((pure_ok_iff ..).mp out).2⟩
  · rintro ⟨h,dir,e,rfl⟩
    have max := (TickProof.envelope _).mp e
    have res : (UInt64.ofNat (cell s d w).q.natAbs).toNat = (cell s d w).q.natAbs := by
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    rw [post,bind ((TickCellGuard.consistent s s d m w).mpr ⟨h,dir,rfl⟩),
      bind ((limit _ _).mpr ⟨e,res,rfl⟩)]
    rfl

def probe (p m : Ptr) : SolanaM Unit := do
  let scratch ← stackAlloc 64
  AdlPermitWitness.residual scratch p m

theorem probed (room : TickCell.Room s p 128)
    (above : s.stackSp.toNat ≤ m.toNat) (fits : m.toNat+83 ≤ 2^64)
    (h : Fields s m x) (limits : Limits x) (pre : cell s p w = c) :
    Spec s (probe p m s) 128 (removable c x (s.readU64 (m+19)).toNat) := by
  let d := s.stackSp-64
  let a := {s with stackSp:=d}
  obtain ⟨space,lo,top⟩ := room
  have delta : d.toNat+64 = s.stackSp.toNat := TickBacking.stack s 64 (by omega)
  have sep : AdlPermitSubtract.Room d p m := ⟨by omega,top,by omega,fits⟩
  have im : Fields a m x := ⟨h.qty,h.weight,h.cash⟩
  have view : cell a p w = c := pre
  obtain ⟨u,image,write⟩ := AdlPermitDifference.calculateImage sep im limits view
  have level : u.stackSp = d := image.frame.level
  obtain ⟨t,fr,last⟩ := checked (s:=u) (d:=d) ⟨by rw [level];omega,by rw [level];exact Nat.le_refl _,by omega⟩ m w
  have lotEq : signed (value u (m+27)) = x.q := by
    have m27 : (m+27).toNat = m.toNat+27 := u64_add_ofNat_toNat_noWrap (k:=27) (by omega)
    rw [image.frame.read _ (by omega) (by omega),lot im limits]
  have effect : Frame s t 128 := by
    have := fr.level
    rw [level] at this
    refine ⟨by omega,?_,fr.trace.trans image.frame.trace⟩
    intro i hi
    exact (fr.keep i (by rw [level];omega)).trans (image.frame.keep i (by omega))
  have decide (v : SvmState) :
      probe p m s = .ok () v ↔ removable c x (s.readU64 (m+19)).toNat ∧ v = t := by
    rw [probe,bind (show stackAlloc 64 s = .ok d a by rfl),parts]
    constructor
    · intro op
      obtain ⟨⟨⟩,j,g,r⟩ := (bind_ok_iff ..).mp op
      obtain ⟨good,rfl⟩ := (guardTest im limits view).mp g
      obtain ⟨⟨⟩,k,sets,checks⟩ := (bind_ok_iff ..).mp r
      obtain ⟨range,rfl⟩ := (write _).mp sets
      have result := (last _).mp checks
      rw [lotEq,readback image limits view good range] at result
      exact ⟨⟨good.1,good.2.1,good.2.2.1,good.2.2.2.1,good.2.2.2.2,range.1,range.2,
        result.1,result.2.1,result.2.2.1⟩,result.2.2.2⟩
    · rintro ⟨⟨pos,gen,ok,dir,funds,min,max,final,side,env⟩,rfl⟩
      have good : valid c x (a.readU64 (m+19)).toNat := ⟨pos,gen,ok,dir,funds⟩
      have range : allowed c x := ⟨min,max⟩
      rw [bind ((guardTest (t:=a) im limits view).mpr ⟨good,rfl⟩),bind ((write u).mpr ⟨range,rfl⟩),
        last,lotEq,readback image limits view good range]
      exact ⟨final,side,env,rfl⟩
  exact ⟨by simp [GovernProof.Success,decide],fun v op => by rw [((decide v).mp op).2];exact effect⟩

end Program.AdlPermitResidual
