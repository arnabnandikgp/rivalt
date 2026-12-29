import BankFundService

namespace Program.BankFundBank
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundScope BankFundRequired
variable {num : Ptr} {bs : Bytes} {a : Raw}
open ObserveFundRoute BankSetupSpace
variable (body : Body xs (receiver s p xs len)) (h : BankFundService.Runtime s p xs len e keys)
    (yes : auth (slots p xs len) s = .ok () t)
open BankFundService
include body h yes

theorem firstBank :
    ObserveFundRecord.Context t (accPtr p xs 0) (accPtr p xs 3) (accPtr p xs 6) (accPtr p xs 8)
      (OwnerPair.program p xs len) e (row s p xs 0) (row s p xs 3) (row s p xs 6) (row s p xs 8) false := by
  have f := start body h yes
  have tab := (context body h).table
  have level := f.level
  have room := h.room
  have low := h.serialized.low
  have cnt := body.count
  have fresh := BankSetupFresh.linked h.serialized f (i := 6) (j := 8) (by omega) (by omega) (by omega)
    body.parents.1.first body.fund body.system
  rw [body.first] at fresh
  exact bank body h false fresh ((h.service body).first _ yes)
    (fun b w => h.calls.first t w b yes) (by omega) (by omega)
    (keyAfter (slot tab (i := 3) (by omega)).info.address f).bytes

theorem secondBank (ok : fund (slots p xs len) t = .ok () u) :
    ObserveFundRecord.Context u (accPtr p xs 0) (accPtr p xs 3) (accPtr p xs 7) (accPtr p xs 8)
      (OwnerPair.program p xs len) e (row s p xs 0) (row s p xs 3) (row s p xs 7) (row s p xs 8) true := by
  have f := start body h yes
  have tab := (context body h).table
  have lev := f.level
  have room := h.room
  have low := h.serialized.low
  have cnt := body.count
  have one := first body h yes ok
  have depth := one.depth
  have fresh := BankFundMeta.linked h.serialized body f one
  have key := BankSetupRegion.accountKey (j := 6) (i := 3) tab f one.frame (by omega) (by decide) (by decide)
  exact bank body h true fresh ((h.service body).second _ _ yes ok)
    (fun b w => h.calls.second t u w b yes ok) (by omega) (by omega) key.bytes

theorem keeps (ok : fund (slots p xs len) t = .ok () u) (op : openAt u w p xs len true b) :
    (∀ bytes, BytesAt u (AccountView.dataPtr (accPtr p xs 6)) bytes → bytes.length = 283 →
      BytesAt w (AccountView.dataPtr (accPtr p xs 6)) bytes) ∧
    CreateBank.funds w (accPtr p xs 6) = CreateBank.funds u (accPtr p xs 6) := by
  have tab := (context body h).table
  have cnt := body.count
  have f := start body h yes
  have lev := f.level
  have low := h.serialized.low
  have one := first body h yes ok
  have depth := one.depth
  have call := (h.calls.second t u w b yes ok op).frame
  have idx : 6 < xs.length := by omega
  have above := (bound tab idx).base
  have data := (bound tab idx).data
  have pay := BankSetupRegion.beyond tab idx (by decide)
  have stop := BankSetupSpace.boundary tab (i := 6) (j := 7) (by decide) (by omega) (n := 283) (by decide)
  unfold GovernRoute.data at stop
  have owner := BankSetupRegion.owner tab (j := 7) (by omega)
  change Call u w (accPtr p xs 0) (accPtr p xs 7) 150 at call
  constructor
  · intro bytes im len
    exact BankSetupMap.read call im (by omega) (by omega) (by omega)
  · have fit := (accPtr p xs 7).toNat_lt
    have same : BankFrame.same u w (accPtr p xs 6) 88 := by
      intro k ge lt
      exact call.keep k (by omega) (by unfold Outside inSpanNat;constructor <;> omega)
    exact congrArg UInt64.toNat (BankFrame.word same (by omega) 72 (by decide))

theorem linked :
    ObserveFundBank.Context t (slots p xs len) e
      (row s p xs 0) (row s p xs 3) (row s p xs 6) (row s p xs 7) (row s p xs 8) := by
  have cnt := body.count
  have tab := (context body h).table
  exact ⟨firstBank body h yes,fun _ => secondBank body h yes,
    fun _ _ _ ok op => keeps body h yes ok op,
    separate tab (i := 6) (j := 7) (n := 283) (by decide) (by omega) (by decide),
    BankSetupSpace.before tab (i := 6) (j := 7) (by decide) (by omega)⟩

end Program.BankFundBank
