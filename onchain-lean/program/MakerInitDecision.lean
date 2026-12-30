import MakerInitInputs

namespace Program.MakerInitDecision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {pid sys dst count space : Ptr} {system : Raw} {seeds : List Bytes}
    {e : Governance.Env} {args post v : SvmState} {bump : UInt8}

open BankTable (descriptor Table)
open BankWire (message)
open MakerWire (row)
variable {p len : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}

open MakerInitRoute (actor dstB dstP program first second finish Selected)
open MakerInitFunds (runtime)
open BankSetupMap (Service Call)
open MakerDynamic (name data)
open MakerInitBank (ixPtr pidPtr one two bill accounts cash)
open MakerInitPlan (submitted total)
open MakerInitPlace (Layout coin own op Outside)
variable (h : MakerInitBank.Context s p xs len e keys) (four : xs.length = 4)
    (sel : Selected s p xs len)
    (left : one s t p xs len bb) (right : two t u p xs len pb)

abbrev Effect (s u post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (bb pb : UInt8) :=
  MakerInitWrite.Result u post (dstB p xs) (dstP p xs) (row s p xs 0) (row s p xs 1)
    (message s p xs len) bb pb

abbrev request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) := submitted (runtime s e) (message s p xs len) (accounts s p xs) (bill s p xs)

def Allows (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) :=
  xs.length = 4 ∧ ∃ bp, request s p xs len e = some bp

theorem header (yes : request s p xs len e = some (bb,pb))
    (ids : MakerInitTerms.Distinct (row s p xs 0) (row s p xs 1) (row s p xs 2)) :
    Selected s p xs len ∧ 577 ≤ len.toNat := by
  have valid := ((MakerInitTerms.admission ids).mp yes).2
  simp only [MakerInitRule.terms,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at valid
  obtain ⟨⟨⟨⟨⟨⟨tag,size⟩,_⟩,_⟩,_⟩,_⟩,_⟩ := valid
  rw [message,BankWire.length] at size
  exact ⟨⟨by omega,tag⟩,size⟩

include h

theorem commit (ok : MakerInit.entry p s = .ok () post) :
    xs.length = 4 ∧ Selected s p xs len ∧ 577 ≤ len.toNat ∧
    ∃ bb t pb u, request s p xs len e = some (bb,pb) ∧ one s t p xs len bb ∧
      two t u p xs len pb ∧ Effect s u post p xs len bb pb := by
  obtain ⟨n,tag,width,bb,t,pb,u,x,y,z⟩ := (MakerInitRoute.accepted h.input).mp ok
  have bank := MakerInitBank.mapping h n tag
  have firstCall := (MakerInitOpen.first bank.first).mp x
  have secondCall := (MakerInitOpen.second (bank.second _ _ firstCall)).mp y
  have paid := (MakerInitFunds.paid bank firstCall secondCall).1
  have clock := MakerInitInputs.ready h n tag firstCall secondCall width
  have valid : MakerInitRule.terms (runtime s e) (message s p xs len) = true := by
    apply Decidable.byContradiction
    intro no
    obtain ⟨code,v,reject,_⟩ := MakerInitFinish.refused clock tag.2 no
      (actor p xs) (dstB p xs) (dstP p xs) bb pb
    unfold finish at z
    rw [show ixPtr p xs = OwnerPair.message p xs by rfl] at reject
    rw [reject] at z
    contradiction
  obtain ⟨im,low⟩ := MakerInitInputs.inputs h n tag firstCall secondCall width
  obtain ⟨v,op,out,_⟩ := MakerInitFinish.success clock valid low bb pb im
  have eq : v = post := (SvmStep.ok.inj (op.symm.trans z)).2
  subst v
  exact ⟨n,tag,width,bb,t,pb,u,(MakerInitTerms.admission (MakerInitBank.distinct h n)).mpr
    ⟨paid,valid⟩,firstCall,secondCall,out⟩

theorem decision : Allows s p xs len e ↔ ∃ post, MakerInit.entry p s = .ok () post := by
  constructor
  · rintro ⟨n,⟨bb,pb⟩,yes⟩
    have ids := MakerInitBank.distinct h n
    obtain ⟨tag,width⟩ := header yes ids
    obtain ⟨paid,good⟩ := (MakerInitTerms.admission ids).mp yes
    have bank := MakerInitBank.mapping h n tag
    obtain ⟨t,u,x,y⟩ := MakerInitFunds.funded bank paid
    have clock := MakerInitInputs.ready h n tag x y width
    obtain ⟨im,lo⟩ := MakerInitInputs.inputs h n tag x y width
    obtain ⟨post,op,_⟩ := MakerInitFinish.success clock good lo bb pb im
    exact ⟨post,(MakerInitRoute.accepted h.input).mpr ⟨n,tag,width,bb,t,pb,u,
      (MakerInitOpen.first bank.first).mpr x,(MakerInitOpen.second (bank.second _ _ x)).mpr y,op⟩⟩
  · rintro ⟨post,op⟩
    obtain ⟨n,_,_,_,_,_,_,yes,_⟩ := commit h op
    exact ⟨n,_,yes⟩

end Program.MakerInitDecision
