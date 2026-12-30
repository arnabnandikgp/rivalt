import MakerInitFunds

namespace Program.MakerInitTerms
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

open MakerInitSeeds (bookArgs priceArgs bookFrame priceFrame)
open MakerInitOpen (First Second)
open MakerInitPlan (total submitted)
open BankSetupMap (Service Call)
open MakerInitFunds (runtime Permits)
variable {rest : Nat}

structure Distinct (who b a : Raw) : Prop where
  pair : b.account.key ≠ a.account.key
  left : who.account.key ≠ b.account.key
  right : who.account.key ≠ a.account.key

theorem freshBoth :
    (who.signer && who.account.writable && fresh b && fresh a && system.account.key == 0 &&
      system.executable) = true ↔
    CreateFresh.Ready who b system 0 ∧ CreateFresh.Ready who a system 0 := by
  simp [fresh,CreateFresh.Ready,Creation.payer]
  grind

theorem admission (distinct : Distinct who b a) :
    submitted (runtime s e) msg [who,b,a,system] [funds s owner,0,0,rest] = some (bb,pb) ↔
    Permits s owner e who b a system msg bb pb ∧ MakerInitRule.terms (runtime s e) msg = true := by
  simp [submitted,guard,Option.bind_eq_some_iff,and_assoc]

  have link := freshBoth (who := who) (b := b) (a := a) (system := system)
  simp only [Bool.and_eq_true,beq_iff_eq,and_assoc] at link
  constructor
  · rintro ⟨sig,wr,bf,af,sk,ex,_,_,first,_,_,second,rfl,rfl,_,_,_,paid,good,rfl,rfl⟩
    obtain ⟨left,right⟩ := link.mp ⟨sig,wr,bf,af,sk,ex⟩
    exact ⟨⟨left,right,first,second,paid⟩,good⟩
  · rintro ⟨⟨left,right,first,second,paid⟩,good⟩
    obtain ⟨sig,wr,bf,af,sk,ex⟩ := link.mpr ⟨left,right⟩
    exact ⟨sig,wr,bf,af,sk,ex,b.account.key,bb,first,a.account.key,pb,second,rfl,rfl,
      distinct.pair,distinct.left,distinct.right,paid,good,rfl,rfl⟩

theorem residual (paid : total rt ≤ rest) :
    MakerInitPlan.remainderOK rt rest = true ↔
      rest-total rt = 0 ∨ rent rt 0 ≤ rest-total rt := by
  simp only [MakerInitPlan.remainderOK,Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq]
  omega

end Program.MakerInitTerms
