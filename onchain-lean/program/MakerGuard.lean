import MakerBound

namespace Program.MakerGuard
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid len count : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}

def prepare (actor book acc pid len count : Ptr) : SolanaM Unit := do
  requireSigner actor
  MakerPublish.book book pid
  requireWritable acc 2000
  MakerPublish.price acc book pid
  SolanaM.require (len >= 32) Err.invalidInstructionData
  SolanaM.require (count == 3) 6000

def Ready (e : MakerRule.Env) (who b a : Raw) (len count : Ptr) :=
  who.signer = true ∧ bound e b 619 bookTag (bookSeeds b) = true ∧ a.account.writable = true ∧
    (bound e a 82 priceTag (priceSeeds b a) = true ∧ key a 10 = b.account.key) ∧
    32 ≤ len.toNat ∧ count.toNat = 3

theorem size (h : Ready e who b a len count) :
    619 ≤ b.data.length ∧ 82 ≤ a.data.length := by
  simp only [Ready,bound,Bool.and_eq_true,decide_eq_true_eq] at h
  exact ⟨h.2.1.1.1.1.2,h.2.2.2.1.1.1.1.1.2⟩

theorem quiet (actor book acc pid len count : Ptr) :
    BankTrace.Silent (prepare actor book acc pid len count) := by
  have checks := MakerIdentity.silent book acc pid
  unfold prepare
  apply BankTrace.bind (BankTrace.signature _ _)
  intro
  apply BankTrace.bind checks.1
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  apply BankTrace.bind checks.2
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ => BankTrace.require _ _

theorem last (len count : Ptr) (s t : SvmState) :
    (SolanaM.require (len >= 32) Err.invalidInstructionData >>= fun _ =>
      SolanaM.require (count == 3) 6000) s = .ok () t ↔
      (32 ≤ len.toNat ∧ count.toNat = 3) ∧ t = s := by
  simp [bind_ok_iff,require_ok_iff,UInt64.le_iff_toNat_le,← UInt64.toNat_inj,
    and_assoc]

theorem enough (ok : prepare actor book acc pid len count s = .ok () t) :
    32 ≤ len.toNat ∧ count.toNat = 3 := by
  simp only [prepare,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,_,_,_,_,_,v,_,x,pass,done⟩ := ok
  exact ((last len count v t).mp ((bind_ok_iff ..).mpr ⟨(),x,pass,done⟩)).1

end Program.MakerGuard
