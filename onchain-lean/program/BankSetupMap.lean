import BankSetupRent

namespace Program.BankSetupMap
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open OwnerScratch CreateBank CreateSingle
variable {g d sys pid count space : Ptr} {o a y : Raw} {seeds : List Bytes}
open BankSetupSearch

/- Runtime contract on the selected address response and the prepared
System call. No input privileges, lookup success or payment are given. -/
structure Service (s args : SvmState) (g d sys pid count space : Ptr)
    (e : Env) (o a y : Raw) (seeds : List Bytes) : Prop where
  derives : e.derive seeds = CreateFind.result (base s) (search args (base s) count pid)
  bank : CreateFresh.Ready o a y 0 → ∀ b, e.derive seeds = some (a.account.key,b) →
    ∀ u, search args (base s) count pid = .ok 0 u →
    Bank (CreateFind.finish u (base s) count) g d sys pid space (base s)
      o.account.key e.runtime.clearing (funds s g)

theorem mapping (scratch : Scratch s t) (small : count ≤ 5)
    (input : CreateFresh.Linked s g d sys o a y 0)
    (svc : Service s t g d sys pid count space e o a y seeds) :
    Mapping s t g d sys pid (base s) count space e o a y seeds := by
  have top := level scratch.room
  refine ⟨input,by rw [top];exact Nat.le_of_lt s.stackSp.toNat_lt,small,svc.derives,?_,?_,svc.bank⟩
  · intro u ok
    have addr := input.dest.address
    exact (keepInput addr.bytes addr.above (preserved scratch ok).1).data
  · intro u ok
    exact (preserved scratch ok).2

/- System affects only the payer balance and the destination's
owner, lamports, length and allocated data. Its stack is below the input.
A successful invocation cannot publish a clearing event. -/
def Outside (g d space k : Ptr) :=
  ¬ inSpanNat (g+ABI.accLamportsOffset) 8 k ∧
  ¬ inSpanNat (AccountView.ownerPtr d) (48+space.toNat) k

structure Call (s t : SvmState) (g d space : Ptr) : Prop where
  stack : t.stackSp.toNat ≤ s.stackSp.toNat
  keep : ∀ k : Ptr, s.stackSp.toNat ≤ k.toNat → Outside g d space k → t.mem k = s.mem k
  schedule : t.rent = s.rent
  logs : t.logs = s.logs

theorem read {q : Ptr} {bs : Bytes} (call : Call s t g d space) (im : BytesAt s q bs)
    (above : s.stackSp.toNat ≤ q.toNat)
    (payer : (g+ABI.accLamportsOffset).toNat+8 ≤ q.toNat)
    (dst : q.toNat+bs.length ≤ (AccountView.ownerPtr d).toNat) :
    BytesAt t q bs := by
  refine ⟨im.fits,?_⟩
  intro j hj
  have room := im.fits
  have atPtr : (q+UInt64.ofNat j).toNat = q.toNat + j := u64_add_ofNat_toNat_noWrap (by omega)
  rw [call.keep _ (by omega) (by unfold Outside inSpanNat;constructor <;> omega),im.data]

end Program.BankSetupMap
