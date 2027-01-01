import LaneCashSurplus

namespace Program.LaneCashCut
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind refused)
open AccountView (dataPtr)
open LaneCashSerialInput (data)
open LaneCashOpen (check beginRun body)
open LaneCashSample (sample)
open LaneCashDirection (takeStep through)
variable {s t : SvmState} {p len m ip l b r ix layout ma pos lane : Ptr}
    {xs : List SerializedAccSpec} {code : Ptr} {ctx : Ptr} {amount : Ptr} {into : Bool}

def visit (ctx ip r layout : Ptr) : SolanaM Unit := do
  Tick.after ctx r ip layout (← loadU64 ip 45)
  Collect.finish ctx

def beforePages (ctx ma pos lane b r layout ix : Ptr) : SolanaM Unit := do
  LaneCashRisk.previous ctx (dataPtr pos) r layout
  sample (dataPtr pos) ix fun _ amount into => do
    takeStep ctx (dataPtr ma) (dataPtr pos) (dataPtr lane) b r amount into
    visit ctx (dataPtr pos) r layout

def prefixRun (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  let ctx ← beginRun p len xs
  beforePages ctx (accPtr p xs 3) (accPtr p xs 5) (accPtr p xs 4)
    (data p xs 6) (data p xs 8) (data p xs 7) (OwnerPair.message p xs)

def stop : SolanaM Unit := SolanaM.require false 6028

theorem afterStop (k : Unit → SolanaM Unit) : (stop >>= k) = stop := by
  funext s
  exact refused (show stop s = .err 6028 s by rfl) _

theorem branch (ctx m ip l b r amount layout : Ptr) (into : Bool) (k : Unit → SolanaM Unit) :
    (through ctx m ip l b r amount layout 1 into >>= k) =
      ((do
        takeStep ctx m ip l b r amount into
        visit ctx ip r layout : SolanaM Unit) >>= fun _ => stop) := by
  have check : SolanaM.require ((1:Ptr) == 0) 6028 = stop := rfl
  simp only [through,LaneCash.migrate,visit,GovernRole.assoc,check,afterStop]

theorem cut (ctx ma pos lane b r layout ix : Ptr) :
    LaneCashBody.run ctx ma pos lane b r layout ix 1 =
      (beforePages ctx ma pos lane b r layout ix >>= fun _ => stop) := by
  simp only [LaneCashBody.run,beforePages,sample,GovernRole.assoc,branch]

theorem remaining (p len : Ptr) (xs : List SerializedAccSpec) :
    (beginRun p len xs >>= fun ctx => body p xs ctx 1) =
      (prefixRun p len xs >>= fun _ => stop) := by
  simp only [prefixRun,body,cut,GovernRole.assoc]

def Attempt (p len : Ptr) (xs : List SerializedAccSpec) (t : SvmState) (code : Ptr) (post : SvmState) :=
  prefixRun p len xs t = .err code post ∨ (prefixRun p len xs t = .ok () post ∧ code = 6028)

theorem rollback (p len : Ptr) (xs : List SerializedAccSpec) (t : SvmState) :
    ∃ code post, (beginRun p len xs >>= fun ctx => body p xs ctx 1) t = .err code post ∧
      Attempt p len xs t code post := by
  rw [remaining]
  cases op : prefixRun p len xs t with
  | err code post => exact ⟨_,_,refused op _,Or.inl op⟩
  | ok val post =>
    cases val
    rw [bind op]
    exact ⟨6028,post,rfl,Or.inr ⟨op,rfl⟩⟩

end Program.LaneCashCut
