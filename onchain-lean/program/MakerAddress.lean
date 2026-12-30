import MakerHeader

namespace Program.MakerAddress
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid n tag buf off : Ptr} {used : Nat} {k : Key}

open OwnerScratch

def verify (acc pid buf n off : Ptr) : SolanaM Unit := do
  SolanaM.require ((← createProgramAddress buf n pid (buf+off)) == 0) Err.invalidSeeds
  requireKeyEq (buf+off) (name acc) Err.invalidSeeds

theorem accepted :
    verify acc pid buf n off s = .ok () t ↔ checkKey buf n pid off (name acc) s = .ok () t := by
  simp only [verify,checkKey,Owner.check,bind_ok_iff,require_ok_iff,requireKeyEq_ok_iff]

theorem quiet (acc pid buf n off : Ptr) : BankTrace.Silent (verify acc pid buf n off) := by
  unfold verify
  apply BankTrace.bind (BankTrace.response _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ => BankTrace.key _ _ _

theorem derived (acct : Address.Stored s (name acc) k) (pre : Below s t buf)
    (room : buf.toNat + off.toNat + 32 ≤ s.stackSp.toNat)
    (size : buf.toNat + used = s.stackSp.toNat)
    (silent : traceOf t = traceOf s) :
    Spec s (verify acc pid buf n off t) used (target t buf n pid off = some k) := by
  constructor
  · simp only [GovernProof.Success,accepted]
    exact Address.check pre n pid off _ _ acct room
  · intro u ok
    have keep := checkKeyKeep pre n pid off _ room u (accepted.mp ok)
    have tr := quiet acc pid buf n off t
    rw [ok] at tr
    exact ⟨by rw [keep.sp,size],keep.keep,Eq.trans tr silent⟩

end Program.MakerAddress
