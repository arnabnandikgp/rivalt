import AdlPermitPageHeader

namespace Program.AdlPermitPage
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)

open Venue.Tick (Location Member)
open TickLocationImage (locationBytes)
open TickAddress (buffer args)
open GovernInput (Frame below keyAfter)
open CollectSequence (bind)
open GovernCheck (Spec)
variable {s t u v : SvmState} {pid r m a buf : Ptr} {rec raw : Raw} {loc : Location}
    {x : Member} {rt : Runtime} {k : Key} {bump : UInt8} {n : Nat}
open AdlPermitPageData
open AdlPermitPageHeader (run Valid)
open AdlPermitExposure (page removable seeds)

def lookup (s : SvmState) (pid r m : Ptr) :=
  let b := buffer s
  tryFindProgramAddress b 5 pid (b+88) (b+120) (args s r m)

def answer (buf : Ptr) (step : SvmStep UInt64) : Option (Key × UInt8) :=
  match step with
  | .err _ _ => none
  | .ok rc u => if rc = 0 then
      some (BitVec.ofNat 256 (decode (AccountImage.pub (readPubkey u (buf+88)))),u.readU8 (buf+120))
    else none

abbrev Service (s : SvmState) (pid r m : Ptr) (rt : Runtime) (rec : Raw) (loc : Location) :=
  rt.find (seeds rec loc) = answer (buffer s) (lookup s pid r m)

theorem preserved (room : 128 ≤ s.stackSp.toNat) (ok : lookup s pid r m = .ok 0 t) :
    Frame s t 128 := by
  have fr := TickAddress.stores r m room
  have d := TickAddress.depth room
  have top := s.stackSp.toNat_lt
  have q : (buffer s+88).toNat = (buffer s).toNat+88 :=
    u64_add_ofNat_toNat_noWrap (k:=88) (by omega)
  have b : (buffer s+120).toNat = (buffer s).toNat+120 :=
    u64_add_ofNat_toNat_noWrap (k:=120) (by omega)
  unfold lookup at ok
  refine ⟨?_,?_,(CollectCall.quiet ok).trans fr.trace⟩
  · rw [tryFindProgramAddress_preservesStackSp _ _ _ _ _ _ _ _ ok]
    exact fr.level
  · intro j ge
    exact (CollectCall.preserved ok (by omega) j (by omega) (by omega)).trans (fr.keep _ ge)

def validate (pid r m a buf : Ptr) : SolanaM Unit := do
  run pid r m a buf
  AdlPermitWitness.inspect (dataPtr a) m

theorem parts (s : SvmState) (pid r m a : Ptr) :
    AdlPermitWitness.page pid r m a s = match lookup s pid r m with
    | .err code v => .err code v
    | .ok rc v => if rc = 0 then validate pid r m a (buffer s) v
                   else .err Err.invalidAccountData v := by
  let b := buffer s
  change (do
    Owner.check ((← tryFindProgramAddress b 5 pid (b+88) (b+120)) == 0)
    requireNonDup a 6022
    requireKeyEq (keyPtr a) (b+88) 6022
    requireKeyEq (ownerPtr a) pid 6022
    SolanaM.require (!(← AccountView.isExecutable a)) 6022
    SolanaM.require ((← AccountView.dataLen a) == 4393) 6021
    let p := dataPtr a
    SolanaM.require ((← loadU64 p 0) == 0x8340c5cf9cc3b1ee && (← loadU8 p 8) == 7 &&
      (← loadU8 p 9) == (← loadU8 b 120) && (← loadU32 p 10) == (← loadU32 r 75) &&
      (← loadU8 p 14) == (← loadU8 m 1) && (← loadU16 p 15) == (← loadU16 r 79) &&
      (← loadU64 p 17) == (← loadU64 m 2) && (← loadU64 p 25) == 1) 6021
    AdlPermitWitness.inspect p m : SolanaM Unit) (args s r m) = _
  simp only [validate,AdlPermitPageHeader.run,GovernRole.assoc]
  unfold lookup
  cases op : tryFindProgramAddress b 5 pid (b+88) (b+120) (args s r m) with
  | err code v => rw [CollectSequence.refused op]
  | ok rc v =>
    rw [bind op]
    dsimp only
    by_cases nz : rc = 0
    · rw [nz];rfl
    · rw [ite_eq_right_iff.mpr (fun h => False.elim (nz h)),Bool.eq_false_iff.mpr (mt beq_iff_eq.mp nz)]
      rfl

theorem checked (h : Page s pid a rt raw) (w : Witness s r m rec loc x)
    (stack : 256 ≤ s.stackSp.toNat) (svc : Service s pid r m rt rec loc) :
    Spec s (AdlPermitWitness.page pid r m a s) 256 (page rt rec raw loc ∧
      removable (TickCell.entry raw loc.offset) x (word rec 100).toNat) := by
  rw [parts]
  unfold page
  rw [svc]
  cases op : lookup s pid r m with
  | err code v => simp [answer];constructor <;> simp [GovernProof.Success]
  | ok rc v =>
    by_cases nz : rc = 0
    · subst rc
      have fr := preserved (by omega) op
      have level := fr.level
      have im := h.later fr
      have ww := w.later fr
      have hd (t : SvmState) := AdlPermitPageHeader.header (t:=t) im ww (Address.resultKey v (buffer s+88))
        (show v.readU8 (buffer s+120) = v.readU8 (buffer s+120) from rfl)
      simp only [ite_true,answer,Option.some.injEq,Prod.mk.injEq,validate]
      have accepted : ∀ t, run pid r m a (buffer s) v = .ok () t →
          raw.data.length = 4393 ∧ t = v := fun t step => ⟨((hd t).mp step).1.2.2.2.1,((hd t).mp step).2⟩
      by_cases sz : raw.data.length = 4393
      · have inspect := AdlPermitInspect.selected im.data.bytes sz im.data.above (by omega)
          ww.above ww.endPos ww.fields ww.limits ww.off (TickPriorPage.read ww.location).2.2
        rw [ww.generation] at inspect
        have result := GovernCheck.before hd inspect
        refine ⟨result.iff.trans ?_,fun t done => GovernInput.compose fr (result.frame t done)⟩
        simp only [Valid,TickCell.occupied,and_assoc]
        grind
      · constructor
        · simp [GovernProof.Success,bind_ok_iff,hd,Valid,sz]
        · intro t step
          obtain ⟨_,u,first,_⟩ := (bind_ok_iff ..).mp step
          exact False.elim (sz (accepted _ first).1)
    · simp [nz,answer];constructor <;> simp [GovernProof.Success]

end Program.AdlPermitPage
