# frozen_string_literal: true

require "hanami/utils/callbacks"

Hanami::Utils::Callbacks::Chain.class_eval do
  def size
    @chain.size
  end

  def first
    @chain.first
  end

  def last
    @chain.last
  end

  def each(&blk)
    @chain.each(&blk)
  end
end

class Callable
  def call
  end
end

class Action
  attr_reader :logger

  def initialize
    @logger = []
  end

  private

  def authenticate!
    logger.push "authenticate!"
  end

  def set_article(params) # rubocop:disable Naming/AccessorMethodName
    logger.push "set_article: #{params[:id]}"
  end
end

class AuthenticateCallback
  def initialize(logger) = @logger = logger

  def call = @logger.push "authenticate!"
end

class SetArticleCallback
  def initialize(logger) = @logger = logger

  def call(params) = @logger.push "set_article: #{params[:id]}"
end

RSpec.describe Hanami::Utils::Callbacks::Chain do
  before do
    @chain = Hanami::Utils::Callbacks::Chain.new
  end

  describe "#append" do
    it "wraps the given callback with a callable object" do
      @chain.append :symbolize!

      cb = @chain.last
      expect(cb).to respond_to(:call)
    end

    it "appends the callbacks at the end of the chain" do
      @chain.append(:foo)

      @chain.append(:bar)
      expect(@chain.first.callback).to eq(:foo)
      expect(@chain.last.callback).to eq(:bar)
    end

    describe "when a callable object is passed" do
      before do
        @chain.append callback
      end

      let(:callback) { Callable.new }

      it "includes the given callback" do
        cb = @chain.last
        expect(cb.callback).to eq(callback)
      end
    end

    describe "when a Symbol is passed" do
      before do
        @chain.append callback
      end

      let(:callback) { :upcase }

      it "includes the given callback" do
        cb = @chain.last
        expect(cb.callback).to eq(callback)
      end

      it "guarantees unique entries" do
        # append the callback again, see before block
        @chain.append callback
        expect(@chain.size).to eq(1)
      end
    end

    describe "when a block is passed" do
      before do
        @chain.append(&callback)
      end

      let(:callback) { proc {} }

      it "includes the given callback" do
        cb = @chain.last
        expect(cb.callback).to eq(callback)
      end
    end

    describe "when multiple callbacks are passed" do
      before do
        @chain.append(*callbacks)
      end

      let(:callbacks) { [:upcase, Callable.new, proc {}] }

      it "includes all the given callbacks" do
        expect(@chain.size).to eq(callbacks.size)
      end

      it "all the included callbacks are callable" do
        @chain.each do |callback|
          expect(callback).to respond_to(:call)
        end
      end
    end
  end

  describe "#prepend" do
    it "wraps the given callback with a callable object" do
      @chain.prepend :symbolize!

      cb = @chain.first
      expect(cb).to respond_to(:call)
    end

    it "prepends the callbacks at the beginning of the chain" do
      @chain.append(:foo)

      @chain.prepend(:bar)
      expect(@chain.first.callback).to eq(:bar)
      expect(@chain.last.callback).to eq(:foo)
    end

    describe "when a callable object is passed" do
      before do
        @chain.prepend callback
      end

      let(:callback) { Callable.new }

      it "includes the given callback" do
        cb = @chain.first
        expect(cb.callback).to eq(callback)
      end
    end

    describe "when a Symbol is passed" do
      before do
        @chain.prepend callback
      end

      let(:callback) { :upcase }

      it "includes the given callback" do
        cb = @chain.first
        expect(cb.callback).to eq(callback)
      end

      it "guarantees unique entries" do
        # append the callback again, see before block
        @chain.prepend callback
        expect(@chain.size).to eq(1)
      end
    end

    describe "when a block is passed" do
      before do
        @chain.prepend(&callback)
      end

      let(:callback) { proc {} }

      it "includes the given callback" do
        cb = @chain.first
        expect(cb.callback).to eq callback
      end
    end

    describe "when multiple callbacks are passed" do
      before do
        @chain.prepend(*callbacks)
      end

      let(:callbacks) { [:upcase, Callable.new, proc {}] }

      it "includes all the given callbacks" do
        expect(@chain.size).to eq(callbacks.size)
      end

      it "all the included callbacks are callable" do
        @chain.each do |callback|
          expect(callback).to respond_to(:call)
        end
      end
    end
  end

  describe "#run" do
    let(:action) { Action.new }
    let(:params) { Hash[id: 23] }

    describe "when lambdas are passed" do
      before do
        @chain.append -> { logger.push "no_args" }
        @chain.append ->(params) { logger.push "one_arg: #{params[:id]}" }
        @chain.append ->(params, extra = :default) { logger.push "optional: #{params[:id]}, #{extra}" }
        @chain.append ->(*args) { logger.push "splat: #{args.size}" }
        @chain.append ->(params, *rest) { logger.push "req_and_splat: #{params[:id]}, #{rest.size}" }

        @chain.run action, params, :extra
      end

      it "passes the arguments the lambdas accept" do
        expect(action.logger).to eq [
          "no_args",
          "one_arg: #{params[:id]}",
          "optional: #{params[:id]}, extra",
          "splat: 2",
          "req_and_splat: #{params[:id]}, 1"
        ]
      end
    end

    describe "when lambdas with optional params are given fewer arguments" do
      before do
        @chain.append ->(params, extra = :default) { logger.push "optional: #{params[:id]}, #{extra}" }

        @chain.run action, params
      end

      it "uses the default values" do
        expect(action.logger).to eq ["optional: #{params[:id]}, default"]
      end
    end

    describe "when lambdas are given fewer arguments than they require" do
      before do
        @chain.append ->(params, extra) {}
      end

      it "raises an error" do
        expect { @chain.run action, params }.to raise_error(ArgumentError)
      end
    end

    describe "when non-proc callables are passed" do
      before do
        splat_callable = Class.new {
          def initialize(logger) = @logger = logger

          def call(*args) = @logger.push "splat: #{args.size}"
        }

        @chain.append AuthenticateCallback.new(action.logger)
        @chain.append SetArticleCallback.new(action.logger)
        @chain.append splat_callable.new(action.logger)

        @chain.run action, params, :extra
      end

      it "passes the arguments the callables accept" do
        expect(action.logger).to eq [
          "authenticate!",
          "set_article: #{params[:id]}",
          "splat: 2"
        ]
      end
    end

    describe "when Method objects are passed" do
      let(:callbacks_object) {
        Class.new {
          attr_reader :logger

          def initialize(logger) = @logger = logger

          def no_args = logger.push "no_args: #{self.class.name}"

          def one_arg(params) = logger.push "one_arg: #{params[:id]}"

          def optional(params, extra = :default) = logger.push "optional: #{params[:id]}, #{extra}"

          def splat(*args) = logger.push "splat: #{args.size}"

          def req_and_splat(params, *rest) = logger.push "req_and_splat: #{params[:id]}, #{rest.size}"

          def self.name = "CallbacksObject"
        }.new(action.logger)
      }

      before do
        @chain.append callbacks_object.method(:no_args)
        @chain.append callbacks_object.method(:one_arg)
        @chain.append callbacks_object.method(:optional)
        @chain.append callbacks_object.method(:splat)
        @chain.append callbacks_object.method(:req_and_splat)

        @chain.run action, params, :extra
      end

      it "passes the arguments the methods accept" do
        expect(action.logger).to eq [
          "no_args: CallbacksObject",
          "one_arg: #{params[:id]}",
          "optional: #{params[:id]}, extra",
          "splat: 2",
          "req_and_splat: #{params[:id]}, 1"
        ]
      end
    end

    describe "when callables that also respond to #to_proc are passed" do
      before do
        callable = Class.new {
          def call(*) = raise "should use #to_proc"

          def to_proc = proc { |params, extra| logger.push "to_proc: #{params[:id]}, #{extra}" }
        }

        @chain.append callable.new

        @chain.run action, params, :extra
      end

      it "executes the proc returned by #to_proc within the context" do
        expect(action.logger).to eq ["to_proc: #{params[:id]}, extra"]
      end
    end

    describe "when symbols are passed" do
      before do
        @chain.append :authenticate!, :set_article
        @chain.run action, params
      end

      it "executes the callbacks" do
        authenticate = action.logger.shift
        expect(authenticate).to eq "authenticate!"

        set_article = action.logger.shift
        expect(set_article).to eq "set_article: #{params[:id]}"
      end
    end

    describe "when procs are passed" do
      before do
        @chain.append do
          logger.push "authenticate!"
        end

        @chain.append do |params|
          logger.push "set_article: #{params[:id]}"
        end

        @chain.run action, params
      end

      it "executes the callbacks" do
        authenticate = action.logger.shift
        expect(authenticate).to eq "authenticate!"

        set_article = action.logger.shift
        expect(set_article).to eq "set_article: #{params[:id]}"
      end
    end
  end

  describe "#dup" do
    let(:action) { Action.new }

    it "duplicates chain" do
      duplicated = @chain.dup

      @chain.append do
        logger.push "original chain"
      end

      duplicated.append do
        logger.push "duplicated chain"
      end

      @chain.run(action)
      expect(action.logger).to eq(["original chain"])
    end
  end

  describe "#freeze" do
    before do
      @chain.freeze
    end

    it "must be frozen" do
      expect(@chain).to be_frozen
    end

    it "raises an error if try to add a callback when frozen" do
      expect { @chain.append :authenticate! }.to raise_error RuntimeError
    end
  end

  describe "#==" do
    it "is equal to another chain based on its contents" do
      @chain.append :callback_a, :callback_b

      other = @chain.class.new
      other.append :callback_a, :callback_b

      expect(@chain).to eq other
    end
  end
end

RSpec.describe Hanami::Utils::Callbacks::Factory do
  describe ".fabricate" do
    before do
      @callback = Hanami::Utils::Callbacks::Factory.fabricate(callback)
    end

    describe "when a callable is passed" do
      let(:callback) { Callable.new }

      it "fabricates a Callback" do
        expect(@callback).to be_kind_of(Hanami::Utils::Callbacks::Callback)
      end

      it "wraps the given callback" do
        expect(@callback.callback).to eq(callback)
      end
    end

    describe "when a symbol is passed" do
      let(:callback) { :symbolize! }

      it "fabricates a MethodCallback" do
        expect(@callback).to be_kind_of(Hanami::Utils::Callbacks::MethodCallback)
      end

      it "wraps the given callback" do
        expect(@callback.callback).to eq(callback)
      end
    end
  end
end

RSpec.describe Hanami::Utils::Callbacks::Callback do
  before do
    @callback = Hanami::Utils::Callbacks::Callback.new(callback)
  end

  let(:callback) { proc { |params| logger.push("set_article: #{params[:id]}") } }

  it "executes self within the given context" do
    context = Action.new
    @callback.call(context, id: 23)

    invokation = context.logger.shift
    expect(invokation).to eq("set_article: 23")
  end

  describe "when wrapping a Method object" do
    let(:receiver) {
      Class.new {
        def whoami = self
      }.new
    }

    let(:callback) { receiver.method(:whoami) }

    it "executes with the method's receiver as self, not the given context" do
      expect(@callback.call(Action.new, id: 23)).to be(receiver)
    end
  end
end

RSpec.describe Hanami::Utils::Callbacks::MethodCallback do
  before do
    @callback = Hanami::Utils::Callbacks::MethodCallback.new(callback)
  end

  let(:callback) { :set_article }

  it "executes self within the given context" do
    context = Action.new
    @callback.call(context, id: 23)

    invokation = context.logger.shift
    expect(invokation).to eq("set_article: 23")
  end

  it "implements #hash" do
    cb = Hanami::Utils::Callbacks::MethodCallback.new(callback)
    expect(cb.send(:hash)).to eq(@callback.send(:hash))
  end
end
