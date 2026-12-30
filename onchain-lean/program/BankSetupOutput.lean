import BankSetupReady
import ObserveFundEntry

namespace Program.BankSetupOutput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankSetupState ObserveFundBank BankWire BankAuthority
variable {n : Ptr} {ix : Bytes} {e : Env} {xs : List SerializedAccSpec} {z : Slots}
    {o protocol d st prev sys : Raw}
    (link : ObserveFundEntry.Linked s p xs z n e o protocol d m st a f prev sys ix)
    (ok : ObserveSetup.entry p s = .ok () t)

/- The pre-creation account descriptors need not have post-creation
lengths. Read data at the assigned widths from the returned memory. -/
def image (t : SvmState) (slot : Ptr) (old : Raw) (width : Nat) : Raw :=
  {old with data := BankWire.bytes t (AccountView.dataPtr slot) width}

theorem read (r : Raw) {out : Raw} {width : Nat} (len : out.data.length = width)
    (im : BytesAt t (AccountView.dataPtr q) out.data) :
    (image t q r width).data = out.data := by
  subst width
  exact BankWire.readback _ _ _ im

theorem transfer {r g u r' g' u' : Raw} (h : Initial e ix n r g u)
    (a : r'.data = r.data) (b : g'.data = g.data) (c : u'.data = u.data) :
    Initial e ix n r' g' u' := by
  have eq : config g' = config g := by rw [config,config,byte,byte,b]
  refine ⟨by rw [a,h.riskSize],by rw [b,h.fundSize],by rw [c,h.accSize],?_,?_,?_,?_,?_,?_,
    eq.trans h.schedule,by rw [b,h.makers],h.terms,?_,h.clock,?_⟩
  · rw [byte,a];exact h.profile
  · rw [int,a];exact h.zeroIndex
  · rw [word,a];exact h.riskEpoch
  · rw [word,c];exact h.accEpoch
  · simp only [acc,word,int,c];exact h.window
  · rw [c];exact h.observation
  · rw [FundConfig.Valid,eq];exact h.cap
  · rw [int,a];exact h.stop

include link ok in
theorem initialized : Initial e ix n
    (image t z.a a 243) (image t z.f f 283) (image t z.acc prev 150) := by
  obtain ⟨_,_,_,_,_,_,_,_,_,_,_,r,g,u,host,_,_,saved⟩ :=
    ObserveFundEntry.committed link 0 e.derive ok
  obtain ⟨_,_,writes⟩ := saved.writes
  have h := BankSetupState.initial link.form host
  exact transfer h (read _ h.riskSize writes.left) (read _ h.fundSize writes.right)
    (read _ h.accSize saved.state)

end Program.BankSetupOutput
