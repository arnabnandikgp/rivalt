import ProducerLate
import CollectLogLevel

namespace Program.ProducerLevel
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open ProducerRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open ProducerPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}
open ProducerFront (Prepared)
open ProducerServices (Services balance)
open ProducerScope (Scope Away retained together later)

open CollectLogLevel (Stable bind copy)

theorem margin (d dom owner msg : Ptr) (b : UInt8) :
    Stable (ProducerEnroll.writeMargin d dom owner msg b) := by
  unfold ProducerEnroll.writeMargin
  exact bind (by intro s x t h;cases h;rfl) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (by intro s x t h;cases h;rfl) fun _ => by intro s x t h;cases h;rfl

theorem registration (d m p z msg : Ptr) :
    Stable (ProducerEnroll.writeRegistration d m p z msg) := by
  unfold ProducerEnroll.writeRegistration
  exact bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (by intro s x t h;cases h;rfl) fun _ => by intro s x t h;cases h;rfl

theorem save (d o m r p z msg : Ptr) (mb rb : UInt8) :
    Stable (ProducerWrites.save d o m r p z msg mb rb) := by
  unfold ProducerWrites.save
  exact bind (margin _ _ _ _ _) fun _ =>
    bind (by intro s x t h;cases h;rfl) fun _ => registration _ _ _ _ _

end Program.ProducerLevel
